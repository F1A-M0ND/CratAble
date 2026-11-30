# Shared starter library — 30 November 2026

The owner requested GBdeck, Public Test Field and Private Test Field as the global starter content for all accounts, and confirmed deletion of other library content including the private New Deck.

The newly saved public field was found under its actual name `public test feid`. Kept that field and the latest `Private Test Field` (21:56 Thai time), plus `GBdeck`. The earlier duplicate Private Test Field was removed. Existing names, board layouts and deck composition were preserved.

Final Supabase library:

- 1 global deck: GBdeck.
- 2 global fields: public test feid and Private Test Field.
- 11 required global card definitions: c1–c10 and cSP.
- Deck composition: four copies of each c1–c10, plus one cSP = 41 cards.

Deleted 5 old card definitions, 5 other decks, and 4 other fields. No auth accounts, rooms or schema were deleted/changed. Storage blobs were not purged; this operation curated card/deck/field records. Local backups before publication and before deletion, plus a restore script, are in the ignored `.web-tools/global-starters-20261130/` directory.

Execution scripts: `supabase/publish_gb_starter.sql` and `supabase/curate_global_starters.sql`. The cleanup locks reviewed rows, validates their snapshot fingerprints, deletes only the reviewed IDs, and aborts the transaction if data changed or a required starter disappears. These are one-time curation scripts, not automatic deletion of future user-created content.

All starter rows have `owner_id = null`. Existing RLS makes them readable to authenticated users and guests, while writes remain limited to each account's owned records. No per-account duplication or signup trigger is needed. Editing and saving a template continues to create an owned copy through the existing editor behavior.

Validation passed:

- Public REST API: cards, decks and fields accessible, with all 41 deck references resolved (4/4).
- Headless Godot using the rows returned by that public API: both boards restore their components/dimensions; GBdeck displays its top card; all 41 cards draw with the correct names, counts and text faces; extra draw does not create another card (14/14).
- Queries under the authenticated database role using account A, account B and a synthetic future-account UUID each see 11 cards, GBdeck and the two fields. The future-account check validates the RLS rule, not an actual signup.

Evidence: `global-starter-api.json`, `global-starter-play.json`, and `global-starter-visibility.json`. No application code/build change was required: the current client reads these shared database rows.
