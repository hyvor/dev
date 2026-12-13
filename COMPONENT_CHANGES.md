# Component changes for multi-instance support

`./run <component> [worktree]` exports the variables below and then runs `docker compose up` in the component (or worktree) directory. For several instances of the same component to run side by side, each component must stop hard-coding the values that have to be unique. **These changes are not made yet.** Each component repo needs them (small PR per repo).

## Variables

| Variable                  | Main checkout (`./run post`) | Worktree (`./run post post2`) |
| ------------------------- | ---------------------------- | ----------------------------- |
| `COMPONENT_INSTANCE`      | `post`                       | `post2`                       |
| `COMPONENT_HOST`          | `post.hyvor.localhost`       | `post2.hyvor.localhost`       |
| `COMPONENT_INTERNAL_HOST` | `post.hyvor.internal`        | `post2.hyvor.internal`        |
| `COMPONENT_DB`            | `hyvor_post`                 | `hyvor_post2`                 |
| `COMPOSE_PROJECT_NAME`    | `post`                       | `post2`                       |
| `HYVOR_DEV_DIR`           | absolute path of this repo   | same                          |

- `core` is special: its main instance keeps `hyvor.localhost` / `hyvor.internal` (a core worktree `core-x` gets `core-x.hyvor.localhost`).
- `COMPONENT_DB` is `hyvor_<instance>` (lowercase, `-` becomes `_`). `./run` creates it, plus `_testing` and `_e2e` variants, if missing.
- Always give a default so that running `docker compose` directly in the component keeps working, e.g. `${COMPONENT_INSTANCE:-post}`.
- All wildcard certs cover `*.hyvor.localhost`, so `post2.hyvor.localhost` needs no extra TLS setup. Sub-sub-domains (`a.post2.hyvor.localhost`) are NOT covered.

## Changes for every component

1. **Container names**: `container_name: hyvor-${COMPONENT_INSTANCE:-post}-frontend` (same for backend, embed, archive, worker, ...).
2. **Traefik router/service names**: `traefik.http.routers.hyvor-${COMPONENT_INSTANCE:-post}-frontend...` and the same for services and `.service:` references. Duplicate names across instances make Traefik drop both.
3. **Hosts**: ``Host(`${COMPONENT_HOST:-post.hyvor.localhost}`)``
4. **Network alias**: `${COMPONENT_INTERNAL_HOST:-post.hyvor.internal}`
5. **Database**: pass `DATABASE_URL: postgresql://postgres:postgres@hyvor-service-pgsql:5432/${COMPONENT_DB:-hyvor_post}` in `environment:` (real env vars override `.env.dev`). Also check `_testing`/`_e2e` database names in `.env.test`, phpunit config, and e2e profiles, which should derive from `COMPONENT_DB`.
6. **URLs**: pass `URL_APP` (or the component's equivalent) as `https://${COMPONENT_HOST:-post.hyvor.localhost}` through `environment:`, instead of relying on `.env.dev`.
7. **`internal` and `design` mounts**: replace `../internal` with `${HYVOR_DEV_DIR:-..}/internal` (a worktree lives in `worktrees/`, so `../internal` would point to the wrong place). Same for `design`.
8. Remove everything that depended on the old `./run` copying `internal` / `design` into the component (`backend/packages/internal`, `frontend/src/design`), including the `composer.json` `path` repository, if the component mounts them from `HYVOR_DEV_DIR` instead. `./run` no longer syncs or deletes them.

## Per component

### post

- `compose.yaml`: items 1-7 above for `frontend`, `backend`, `embed`, `archive`.
- Embed and archive hosts are separate domains (`hyvorpost.localhost`, `*.hyvorpost.localhost`). Make them instance specific, e.g. `hyvorpost-${COMPONENT_INSTANCE:-post}.localhost`, but keep `hyvorpost.localhost` for the main instance. Archive: ``HostRegexp(`^.+\.<embed host regex>$`)``. They use the HTTP entrypoint, so no TLS needed.
- `archive/.env` (`URL_APP`) and `embed/index.html` (`instance=`) hard-code the app URL. Pass it from the environment (Vite `%VAR%` replacement or env passthrough in compose).
- `backend/.env.dev`: `URL_ARCHIVE` must match the archive host of the instance (pass via `environment:`).

### talk

- `compose.yaml`: items 1-7 for `frontend`, `backend`, `embed`. Embed host `hyvortalk.localhost` becomes instance specific the same way as post.
- `compose.services.yaml` / `compose.final.yaml`: check for the same hard-coded names.
- Backend mounts `../internal` twice (`/app/backend/vendor/...` and `/app/symfony/vendor/...`), update both.

### blogs

- `compose.yaml`: items 1-7 for `frontend`, `backend`, `pebble`.
- `hyvorblogs.localhost` (`HostRegexp(^.+\.hyvorblogs\.localhost$)`) must be instance specific, same as post's archive.
- `lets-encrypt` router (`custom-domain.localhost`) and `pebble` aliases are global: only the main instance should define them (or make them instance specific).
- Mercure CORS (shared service, `compose.yaml` in this repo) lists `https://blogs.hyvor.localhost` explicitly. For worktrees it needs `https://*.hyvor.localhost` (repo-level change, not component-level; to be done when needed).

### relay

- `compose.yaml`: items 1-7 for `frontend`, `backend`, `worker`.
- `simulator.net` container name and alias are global; make them instance specific (`simulator-${COMPONENT_INSTANCE:-relay}.net`) or keep a single shared instance.
- Relay's own URLs / hostnames used for email sending tests (see `dev-testing-mail.md`) may include `relay.hyvor.localhost`/`relay.hyvor.internal`, check them.

### core

- `compose.yaml`: items 1-7 for `frontend`, `backend`, `gotenberg`, `dex`, `e2e`. Default host is `hyvor.localhost` (not `core.hyvor.localhost`) and the alias is `hyvor.internal`.
- `dex` uses the global alias `dex.127.0.0.1.sslip.io` (same as the shared `hyvor-service-dex` in this repo). Only one can run at a time.
- `e2e` uses `DB_DATABASE: hyvor_e2e` and host `core.e2e.localhost`: derive from `COMPONENT_DB`/`COMPONENT_INSTANCE`.
- Other products point to core through `hyvor.internal` / `hyvor.localhost`. Core worktrees are reachable only on their own host. Other products keep talking to the main core instance (dev uses `HYVOR_FAKE=1` for most flows).

### internal

- It is a PHP library; `compose.yaml` is for its tests. Needs items 1-2 and 5 only (container name, DB), if it runs services at all.

## Things that stay shared (single instance)

- Traefik, Postgres, Mailpit, SeaweedFS, Mercure.
- S3: one bucket per component. Worktrees share it unless the component adds a prefix based on `COMPONENT_INSTANCE`.
- Cross-component URLs (blogs -> Mercure, post -> relay) point to the main instances.
