# CratAble public web deployment

## GitHub Pages (primary)

Public URL: https://wkmm2.github.io/cratable/

Served from the `main` branch of https://github.com/wkmm2/cratable (runtime
export files only; source stays in F1A-M0ND/CratAble). Update with:

    ./tools/deploy_github_pages.ps1            # build + publish
    ./tools/deploy_github_pages.ps1 -SkipBuild # publish existing build/web

GitHub Pages accepts the uncompressed `index.wasm`, so no gzip loader patch is
needed. Add `https://wkmm2.github.io/cratable/` to Supabase Auth's redirect
URLs for email password recovery on this domain.

## Sites (previous deployment)

Public URL: https://cratable.shininghibiscus3.chatgpt.site

The browser downloads the Godot game from Sites. Accounts, personal libraries,
images, room presence and multiplayer messages use the existing Supabase project
`oprwntnvhqxuhztuakdx`. No desktop server needs to remain running for this URL.
The client contains the public API key; private data remains protected by the
existing database and Storage policies. No service-role key is deployed.

## Playing together

Use a recent desktop Chrome or Edge browser. Each player opens the public URL
and signs in with their own account (or registers a username and password).
Choose PLAY → PLAY ONLINE. One player creates a room and chooses a field;
the other refreshes the room list and joins it. GBdeck and the two starter
fields remain available to every account. Local saves at `127.0.0.1` do not
automatically transfer to this new browser origin; use cloud saves or export/import.

## Updating the same deployment

Site project: `appgprj_6b0d94915a788191a8a6681b33bed98e`.
Local Site checkout: `.web-tools/cratable-site` (ignored by the app repository).
Keep its `.openai/hosting.json` and reuse this project, rather than creating a
new Site for an update. The Site has its own source repository; publishing here
does not push the original GitHub repository.

1. Export the production game with `tools/build_web.ps1`.
2. Run `tools/prepare_sites.py` in this application repository.
3. Test the resulting `dist/` on a local HTTP server.
4. Use the Sites source workflow to commit, push and package the exact generated
   state, then save that version and deploy it to the existing public Site.
5. Verify that the game starts from the public URL and that Host and Guest can
   both use it. Preserve the resulting version and deployment identifiers.

The export's WASM exceeds the static host's individual asset limit. The packaging
script stores it as `index.wasm.gz` and adapts only Godot's preloader to decode
the asset through `DecompressionStream`. The game data file stays uncompressed.
Do not add `Content-Encoding: gzip` for this file: the host also compresses HTTP
responses, so the downloaded asset has to be decoded separately by the loader.
The packaging script checks the expected preloader shape and asset sizes before
publication. It copies only the runtime export files, not source documents,
credentials or QA account data.

## Scope

This is a public test deployment. Hosting and Supabase usage remain subject to
their account quotas; no unlimited-capacity or latency guarantee is implied.
Username accounts do not require email. Email password-recovery redirects need
the public domain allowed in Supabase Auth's URL configuration before that flow
can be treated as verified on this deployment.
