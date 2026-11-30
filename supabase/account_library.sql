-- Adds ownership to new resources. Existing resources remain read-only templates.
-- Apply to the primary project only after the owner's approval.
begin;
do $migration$
declare resource text; old_policy record;
begin
  foreach resource in array array['cards', 'decks', 'fields'] loop
    execute format('alter table public.%I add column if not exists owner_id uuid references auth.users(id) on delete cascade', resource);
    execute format('alter table public.%I alter column owner_id set default auth.uid()', resource);
    execute format('alter table public.%I enable row level security', resource);
    execute format('create index if not exists %I on public.%I(owner_id)', resource || '_owner_idx', resource);
    for old_policy in select policyname from pg_policies where schemaname = 'public' and tablename = resource loop
      execute format('drop policy %I on public.%I', old_policy.policyname, resource);
    end loop;
    execute format('revoke all on public.%I from anon, authenticated', resource);
    execute format('grant select on public.%I to anon, authenticated', resource);
    execute format('grant insert, update, delete on public.%I to authenticated', resource);
    execute format('create policy read_library on public.%I for select to anon, authenticated using (owner_id is null or owner_id = (select auth.uid()))', resource);
    execute format('create policy insert_own on public.%I for insert to authenticated with check (owner_id = (select auth.uid()))', resource);
    execute format('create policy update_own on public.%I for update to authenticated using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()))', resource);
    execute format('create policy delete_own on public.%I for delete to authenticated using (owner_id = (select auth.uid()))', resource);
  end loop;
end $migration$;

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('private-card-images', 'private-card-images', false, 12582912, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists private_card_images_select on storage.objects;
drop policy if exists private_card_images_insert on storage.objects;
drop policy if exists private_card_images_delete on storage.objects;
create policy private_card_images_select on storage.objects for select to authenticated
using (bucket_id = 'private-card-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy private_card_images_insert on storage.objects for insert to authenticated
with check (bucket_id = 'private-card-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy private_card_images_delete on storage.objects for delete to authenticated
using (bucket_id = 'private-card-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
-- The old public image bucket remains readable by existing templates.
drop policy if exists "Allow anonymous uploads" on storage.objects;
notify pgrst, 'reload schema';
commit;
