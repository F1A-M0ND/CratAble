-- Approved by project owner: publish GBdeck and its required cards as global starters.
-- Snapshot: .web-tools/global-starters-20261130/library-before.json
-- This step changes ownership only; no rows are deleted.
begin;
do $publish$
declare deck_row public.decks%rowtype; actual_ids uuid[]; expected_ids uuid[] := array['09ee3333-4be7-46e3-ad19-fee08520a0c2'::uuid,'294b1d92-78d1-4ca6-af6f-6db9c6a2f694'::uuid,'38692411-e714-4978-b954-9717501403b6'::uuid,'52e0c3e5-3200-4e47-aaac-bc3d83d68b6c'::uuid,'6592228e-5d49-48f3-a843-e0c5f734363e'::uuid,'664a4e96-ba0d-442f-be53-3aadfd24862c'::uuid,'6656a936-57ab-43db-81d6-fce577873f12'::uuid,'79fd1b06-c303-4055-8a71-7e9368969eb1'::uuid,'9ec6a7d6-d64a-46f9-bf7f-e544961196e5'::uuid,'b156e5be-d4bc-40d1-b640-d42bbe0a07b7'::uuid,'ed999409-df53-4c9d-8162-26663729e5eb'::uuid];
begin
  select * into strict deck_row from public.decks
    where id='56f35b1f-2f88-466f-80e4-731ff90c2bbd' and name='GBdeck' for update;
  select array_agg(distinct k.key::uuid order by k.key::uuid) into actual_ids
    from jsonb_array_elements(deck_row.cards_data::jsonb->'groups') g
    cross join lateral jsonb_object_keys(g->'cards') as k(key);
  if not (actual_ids @> expected_ids and expected_ids @> actual_ids) then
    raise exception 'GBdeck card references changed. Review the new dependencies first.';
  end if;
  if (select count(*) from public.cards where id=any(expected_ids)) <> 11 then
    raise exception 'A required starter card is missing.';
  end if;
  update public.cards set owner_id=null where id=any(expected_ids);
  update public.decks set owner_id=null where id=deck_row.id;
end $publish$;
commit;
select 'decks' as kind, name, owner_id is null as is_global from public.decks where id='56f35b1f-2f88-466f-80e4-731ff90c2bbd'
union all select 'cards',name,owner_id is null from public.cards where id=any(array['09ee3333-4be7-46e3-ad19-fee08520a0c2'::uuid,'294b1d92-78d1-4ca6-af6f-6db9c6a2f694'::uuid,'38692411-e714-4978-b954-9717501403b6'::uuid,'52e0c3e5-3200-4e47-aaac-bc3d83d68b6c'::uuid,'6592228e-5d49-48f3-a843-e0c5f734363e'::uuid,'664a4e96-ba0d-442f-be53-3aadfd24862c'::uuid,'6656a936-57ab-43db-81d6-fce577873f12'::uuid,'79fd1b06-c303-4055-8a71-7e9368969eb1'::uuid,'9ec6a7d6-d64a-46f9-bf7f-e544961196e5'::uuid,'b156e5be-d4bc-40d1-b640-d42bbe0a07b7'::uuid,'ed999409-df53-4c9d-8162-26663729e5eb'::uuid])
order by kind,name;
