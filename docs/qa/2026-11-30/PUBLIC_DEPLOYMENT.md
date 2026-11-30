# Public deployment verification — 30 November 2026

URL: https://cratable.shininghibiscus3.chatgpt.site

Public Sites version 2 deployed successfully. Source commit:
`445d8b3b1caeea7ae6c534757f08795d2c1d9e70`.
Site: `appgprj_6b0d94915a788191a8a6681b33bed98e`.
Version: `appgprj_6b0d94915a788191a8a6681b33bed98e~appgver_ab5fed79db20819181771591dd31a912`.
Deployment: `appgdep_6b0d982994288191b47cff4c08c233e7`.

## What changed

Published the current production Godot export to public HTTPS hosting. Added
`tools/prepare_sites.py` to package the export for this host, and documented
updates in `docs/DEPLOYMENT.md`. The application continues using its existing
Supabase Auth, database, Storage and Realtime backend.

Version 1 exposed a deployment issue: the host applied HTTP compression to
already-compressed engine bytes. Its deployment completed, but the game could
not load. Version 2 serves a separate `.wasm.gz` asset and decodes it in Godot's
preloader. Local preview and the public URL both loaded the corrected engine.
The decoded public WASM hash matched the local export:
`99962b29677e42f3ba0258bd90fdc52ad90295954c4473e816ad02cfe5ff1d4f`.
The production PCK hash is
`221221343424b847180b0cf442ad265d26fb0c10e4da72b97ac92a35011df52e`.

## Live test

Chrome 158.0.8127.88 and Edge 158.0.4370.45 ran in separate browser profiles on
the same Windows computer, using the public URL. Actions were mouse clicks,
typing and dragging against the actual game canvas. Screenshots, Supabase HTTP
responses and received Realtime messages provided evidence. The production
export did not include the local QA scene observer. This was a functional
online test, not a measurement of latency between two physical notebooks.

| Check | Result |
| --- | --- |
| Public game starts in both browsers | Passed |
| Register two new username/password accounts without email | Passed |
| Host creates a real room and chooses the public starter field | Passed |
| Guest sees the room and joins | Passed |
| Guest opens deck picker and selects GBdeck | Passed |
| Host receives the selected deck with 41 initial cards | Passed |
| Guest draws a card into their hand | Passed |
| Host draws; Guest receives the deck update | Passed |
| Guest places a hand card on the table; Host sees it | Passed |
| Dice results are transmitted in both directions | Passed |
| Counter changes are transmitted in both directions | Passed |
| Both players leave through the UI | Passed |
| Empty room changes to `closed` and disappears from room list | Passed |
| Godot script errors or browser page errors in this session | None observed |

The command runner recorded 16 successful assertions, including session
revocation. One earlier assertion compared the runtime deck instance ID with
the library name and failed because the assertion inspected the wrong field.
It was corrected to check `deck_data.deck_name` and the 41-card draw pile;
that check passed. This was a test-script correction, not a skipped product
failure. Raw results remain under `.web-tools/deploy-qa-20261130/` locally.

## Cleanup and limits

Both QA accounts were signed out globally before deletion. The closed QA room
and those two accounts were removed with exact ID/name guards. Database checks
confirmed zero remaining QA accounts/rooms from this run and the starter
library remained at 11 cards, 1 deck and 2 fields. No personal library or real
room was removed in this deployment test.

The tests cover the public deployment and basic two-player flow. They do not
establish performance under many simultaneous rooms, different physical
networks, mobile gameplay, or complete absence of bugs. Email recovery links
were not tested here; Supabase Auth URL allowlisting and an actual email round
trip remain separate verification work. Username/password registration and
online play worked without email.
