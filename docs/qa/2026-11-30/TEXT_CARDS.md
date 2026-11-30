# Name-only cards — 30 November 2026

Cards can now be created without importing an image. The face displays the card name on a pale blue card, with Thai/English wrapping and font size fitted to the available space. Card dimensions remain independent of the title. Importing an image later replaces the text face.

The same face is used in the editor, card library, deck builder, field/play modes, private hand, top-of-deck preview, pile/peek/insertion views, and inspector/zoom. Text overlays do not capture mouse input or impose a minimum card size. Card backs cover the title when flipped. Empty decks clear the old title. Missing, empty and nullable image fields are supported. No image file is generated or uploaded for a name-only card.

Validation:

| Check | Result |
|---|---:|
| Name-only card regression (`tests/text_cards.tscn`) | 46/46 |
| Deck top preview | 22/22 |
| Inspector images | 8/8 |
| Card zones and piles | 100/100 |
| Browser image imports | 14/14 |
| Hand orientation | 40/40 |
| Local creator/play workflow | 23/23 |
| Chrome mouse/keyboard workflow with real Supabase QA account | 9/9 |
| Two peers over Supabase Realtime | 47/47 |

The browser workflow entered a mixed Thai/English name, saved without an image locally and to the QA account, reopened the card, reloaded the browser, and imported an image afterward. The online suite includes replication of text faces to Host/Guest and drawing them into each player's private hand. It uses a temporary Realtime channel, without creating a production game room.

The cloud test used the existing card schema and RLS. The temporary QA card was deleted, its session revoked, and the QA account deleted; SQL verification found zero remaining test cards/accounts. No schema or auth-setting changes were needed.

One initial workflow run counted an extra card left by a preceding test in the same sandbox; rerunning in a separate empty test profile passed 23/23. The new test's overlapping dialogs and exit-time audio cleanup were corrected in the test harness. Final targeted runs had no script/runtime errors.

These checks cover this feature and the listed regressions; they are not a claim that every possible application bug has been eliminated. Browser interaction was tested in Chrome on this computer, not on all mobile devices or networks.

Evidence: `text-card-local.json`, `text-card-browser.json`, `text-card-online.json`, `text-card-editor.png`, and `text-card-library.png` in this directory. The local web build is served at `http://127.0.0.1:8060`.

Implementation references: [Godot TextParagraph](https://docs.godotengine.org/en/stable/classes/class_textparagraph.html) for shaping/wrapping and measurement; [Supabase tables and data](https://supabase.com/docs/guides/database/tables) for the existing data API/schema verification.
