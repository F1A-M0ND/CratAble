-- User authorized removal of all other cards/decks/fields, including private New Deck.
-- Keep latest Private Test Field, public test feid, GBdeck, and its 11 card types.
-- Backup (ignored, local): .web-tools/global-starters-20261130/library-before-cleanup.json
-- Refuse deletion if any reviewed row was changed or removed meanwhile.
begin;
do $cleanup$
declare
  fingerprints jsonb := '{"cards":{"09ee3333-4be7-46e3-ad19-fee08520a0c2":"ffe5b45d7d296670ece621d8510f3aa8","1de5e1ea-839d-458e-acea-1fe23b23d75a":"acc14b617bcaadabc836748baae786b3","294b1d92-78d1-4ca6-af6f-6db9c6a2f694":"efa1c110aa3e85e78b44d74759f4438f","37a1755e-7ff9-4095-b94f-3b775c6e77fd":"7fb31e8a6937c11f5cc5c23e85547de4","38692411-e714-4978-b954-9717501403b6":"540c3bec9cbbfdef05636113a96bd5af","52e0c3e5-3200-4e47-aaac-bc3d83d68b6c":"7b021a75c391ea242d130d1ae0689358","5eb410f5-4b72-4695-9cba-c79b95402d10":"05e4658611978f40029b649bb8ee3aae","6592228e-5d49-48f3-a843-e0c5f734363e":"0c701a75d623591c1e7f26753f1e5bfd","664a4e96-ba0d-442f-be53-3aadfd24862c":"3b42fac3a98dc6a33718e7d69f46a3f5","6656a936-57ab-43db-81d6-fce577873f12":"dfa1ceb86c7071243ce1ae32eca47540","79fd1b06-c303-4055-8a71-7e9368969eb1":"bfcda0f8c5fcbcc36d864221a316c53c","9ec6a7d6-d64a-46f9-bf7f-e544961196e5":"6316704d669d9a244702f5d56d6bb082","9fbcc1dc-1a0a-48ad-85c2-63ac5fdb39a1":"17bb6ff6a13180b5ad84a2f3b80a0fd1","b156e5be-d4bc-40d1-b640-d42bbe0a07b7":"4e85a64251fe5e4ec0b978ec352e315d","e2e90dbd-d8cd-4e3b-818d-23b070e1f55a":"d3b7bc9a89c5b252d97ca05a5e47c797","ed999409-df53-4c9d-8162-26663729e5eb":"8bd4ef298a8c40d63c8b6a4664bd7ee4"},"decks":{"22bdd24a-2a9d-49e3-b8ef-988c8e758dcf":"756de684755addb891e9510d3d7ee254","257ed207-6b6b-419b-a729-700c85dfdf6a":"725c5989b70c91a64747472925bda059","43a4da25-ee68-4c9f-818d-5f0eeddaefea":"4160234114616a67604e9238eeb32716","56f35b1f-2f88-466f-80e4-731ff90c2bbd":"fbfdc59849b5286389621d469fe67012","8710ae7a-df5e-4cb7-ba74-44f3b33daff1":"f2b44091db23a0d00a11b150a72ea8b7","935214b1-d1cc-468f-9686-982e871d8aa3":"0078c514cc5ab9a5d30ce715033ade95"},"fields":{"4e158e6f-fed8-4321-94f0-4576793b79bc":"d4a21fdcef04b350d0b98f911fcdab19","529f5ca3-f809-430c-bb87-11a5b4e52d72":"ffbea017a107c6bf364b56404a19577b","5b160730-cf0d-4611-81c1-6db1a18e378d":"a6fb4f114913375abe7b07df0ac58bb4","837c80f9-d93d-46ac-a496-d1103a44317a":"9f10a302e3919f04389713569c50a2ff","d4f3d3a7-48a6-4446-a1b2-cf343a56888c":"d8acc42c87563f41096c9ad8e62c6453","fb442380-ddb0-4ea4-be3a-772feb9921e6":"ae99b2b335e35480a61a13380f52f453"}}'::jsonb;
  resource text;
  expected record;
  current_hash text;
begin
  foreach resource in array array['cards','decks','fields'] loop
    for expected in select key,value from jsonb_each_text(fingerprints->resource) loop
      execute format('select md5(to_jsonb(r)::text) from public.%I r where id=$1 for update',resource)
        into current_hash using expected.key::uuid;
      if current_hash is distinct from expected.value then
        raise exception 'Reviewed % row % changed; refresh the backup before continuing.',resource,expected.key;
      end if;
    end loop;
  end loop;
  update public.fields set owner_id=null where id=any(array['d4f3d3a7-48a6-4446-a1b2-cf343a56888c'::uuid,'fb442380-ddb0-4ea4-be3a-772feb9921e6'::uuid]);
  delete from public.fields where id=any(array['837c80f9-d93d-46ac-a496-d1103a44317a'::uuid,'529f5ca3-f809-430c-bb87-11a5b4e52d72'::uuid,'5b160730-cf0d-4611-81c1-6db1a18e378d'::uuid,'4e158e6f-fed8-4321-94f0-4576793b79bc'::uuid]);
  delete from public.decks where id=any(array['43a4da25-ee68-4c9f-818d-5f0eeddaefea'::uuid,'257ed207-6b6b-419b-a729-700c85dfdf6a'::uuid,'22bdd24a-2a9d-49e3-b8ef-988c8e758dcf'::uuid,'935214b1-d1cc-468f-9686-982e871d8aa3'::uuid,'8710ae7a-df5e-4cb7-ba74-44f3b33daff1'::uuid]);
  delete from public.cards where id=any(array['1de5e1ea-839d-458e-acea-1fe23b23d75a'::uuid,'9fbcc1dc-1a0a-48ad-85c2-63ac5fdb39a1'::uuid,'37a1755e-7ff9-4095-b94f-3b775c6e77fd'::uuid,'e2e90dbd-d8cd-4e3b-818d-23b070e1f55a'::uuid,'5eb410f5-4b72-4695-9cba-c79b95402d10'::uuid]);
  if (select count(*) from public.cards where id=any(array['09ee3333-4be7-46e3-ad19-fee08520a0c2'::uuid,'294b1d92-78d1-4ca6-af6f-6db9c6a2f694'::uuid,'38692411-e714-4978-b954-9717501403b6'::uuid,'52e0c3e5-3200-4e47-aaac-bc3d83d68b6c'::uuid,'6592228e-5d49-48f3-a843-e0c5f734363e'::uuid,'664a4e96-ba0d-442f-be53-3aadfd24862c'::uuid,'6656a936-57ab-43db-81d6-fce577873f12'::uuid,'79fd1b06-c303-4055-8a71-7e9368969eb1'::uuid,'9ec6a7d6-d64a-46f9-bf7f-e544961196e5'::uuid,'b156e5be-d4bc-40d1-b640-d42bbe0a07b7'::uuid,'ed999409-df53-4c9d-8162-26663729e5eb'::uuid]) and owner_id is null) <> 11
    or (select count(*) from public.decks where id='56f35b1f-2f88-466f-80e4-731ff90c2bbd' and owner_id is null) <> 1
    or (select count(*) from public.fields where id=any(array['d4f3d3a7-48a6-4446-a1b2-cf343a56888c'::uuid,'fb442380-ddb0-4ea4-be3a-772feb9921e6'::uuid]) and owner_id is null) <> 2 then
    raise exception 'Starter validation failed; roll back all changes.';
  end if;
end $cleanup$;
commit;
select 'cards' as kind,count(*) as total,count(*) filter(where owner_id is null) as global from public.cards
union all select 'decks',count(*),count(*) filter(where owner_id is null) from public.decks
union all select 'fields',count(*),count(*) filter(where owner_id is null) from public.fields;
