# AGENT.md — Operations Runbook for `agy` CLI on `mediaserver`

Use this file when running `agy` directly on the target host (`mediaserver`, `192.168.0.71`, Debian 13 `trixie`) to migrate off CasaOS and operate the Docker Compose stacks under `/opt/stacks`.

See [`SERVER_AUDIT.md`](SERVER_AUDIT.md) for the pre-migration hardware/container inventory and [`README.md`](README.md) for the port map and user-facing documentation.

---

## 1. Hard Safety Invariants (Never Violate)

1. **Zero media or AppData deletion:**
   - NEVER delete or overwrite `/DATA/Media/Audiobooks` (83 GiB), `/DATA/Media/*`, `/DATA/Downloads`, or `/DATA/AppData/*` without first running [`scripts/01-preflight-backup.sh`](scripts/01-preflight-backup.sh).
   - Notice the case sensitivity: `/DATA/Media/Audiobooks` (capital `A`, 83 GiB) vs `/DATA/Media/audiobooks` (empty lowercase duplicate). Only ever remove lowercase `audiobooks` if empty.
2. **Preserve existing Immich database credentials:**
   - Before recreating `immich-*`, inspect `/var/lib/casaos/apps/big-bear-immich/docker-compose.yml` (or live `docker inspect immich-postgres`) and copy the exact existing `DB_USERNAME`, `DB_PASSWORD`, and `DB_DATABASE_NAME` into `/opt/stacks/apps-stack/.env`. Mismatched credentials will fail against existing `/DATA/AppData/big-bear-immich/pgdata`.
3. **Never commit secrets:**
   - Keep `.env`, `arr-stack/slusk/config.toml`, `arr-stack/recyclarr/recyclarr.yml`, and `arr-stack/homepage/*.yaml` out of git (enforced by [`.gitignore`](.gitignore)).
4. **Prevent overlapping app conflicts:**
   - **Soulseek (`slusk` vs `slskd`):** Do not log `slusk` (native backend) and `slskd` into the same Soulseek account simultaneously. Either configure `slusk` with `backend = "slskd"`, use separate Soulseek accounts, or disable one while evaluating.
   - **Music (`droppedneedle` vs `lidarr`) & Books (`athenaeum` vs `listenarr`):** Until the user chooses a primary tool, keep automatic file moving/renaming disabled on the secondary/trial app so two services do not reorganize the same media folders concurrently.
5. **No global `OPENAI_API_KEY` leak:**
   - Keep `OPENAI_API_KEY` scoped strictly inside `/opt/stacks/apps-stack/.env` for `big-bear-open-webui`.

---

## 2. Target Host Directory Architecture

* **Compose Stacks Repo:** `/opt/stacks`
  * `/opt/stacks/infra-stack/compose.yml` — `nginxproxymanager`, `cloudflared`, `tailscale`, `dockhand`
  * `/opt/stacks/apps-stack/compose.yml` — `immich-*`, `home-assistant`, `vaultwarden`, `actualbudget`, `open-webui`, `obsidian`, `dsh-harness`
  * `/opt/stacks/arr-stack/compose.yml` — All ARR, media, downloader, Surfshark VPN (`gluetun`), and new evaluation apps
* **Persistent Data & Media:** `/DATA`
  * `/DATA/AppData/<service>/...` — Container configs and databases
  * `/DATA/Media/{Movies,TV Shows,Music,Audiobooks,Books,Comics,Manga,Podcasts,Stream}`
  * `/DATA/Downloads/{incomplete,imports,slusk,slskd/complete}`
* **Shared Docker Network:** External bridge network `arrstack` (created before stack deployment).

---

## 3. Execution Runbook for `agy` on `mediaserver`

Follow these phases in order when executing the migration on the live host:

### Phase 1 — Inspect & Backup
1. Verify current container state and read existing credentials/tokens from `/var/lib/casaos/apps/*/docker-compose.yml` (especially `big-bear-immich` DB credentials and any active `OPENAI_API_KEY` for `big-bear-open-webui`).
2. Run:
   ```bash
   /opt/stacks/scripts/01-preflight-backup.sh
   ```
3. Confirm the backup archive exists under `/DATA/backup/casaos-migration-*`.

### Phase 2 — Unify Storage Paths
1. Preview changes first:
   ```bash
   /opt/stacks/scripts/02-unify-storage.sh --dry-run
   ```
2. Check free space (`df -h /DATA`) and stop containers currently writing to `/mnt/DATA/Media` or `/path/to/data` (`radarr`, `sonarr`, `jellyfin`, `decypharr`, `Navidrome`) before running live:
   ```bash
   /opt/stacks/scripts/02-unify-storage.sh
   ```

### Phase 3 — Populate Secrets & Runtime Configs
1. Create `.env` files from `.env.example` in `infra-stack/`, `apps-stack/`, and `arr-stack/`.
2. Populate required values:
   * `apps-stack/.env`: `IMMICH_DB_USERNAME`, `IMMICH_DB_PASSWORD`, `IMMICH_DB_NAME`, and `OPENAI_API_KEY`.
   * `arr-stack/.env`: `SURFSHARK_WIREGUARD_PRIVATE_KEY` (and `SURFSHARK_WIREGUARD_ADDRESSES`), `RECYCLARR_API_KEY` (`openssl rand -hex 32`), `SLUSK_DB_PASSWORD`, and optional `LIBRASEER_*` / `HOMEPAGE_ALLOWED_HOSTS`.
3. Copy config templates into `/DATA/AppData`:
   * `/opt/stacks/arr-stack/slusk/config.toml.example` → `/DATA/AppData/slusk/config/config.toml` (fill in Lidarr API key, Soulseek credentials, and `SLUSK_DB_PASSWORD`).
   * `/opt/stacks/arr-stack/recyclarr/recyclarr.yml.example` → `/DATA/AppData/recyclarr/config/recyclarr.yml` (fill in Radarr/Sonarr API keys).
   * `/opt/stacks/arr-stack/homepage/services.yaml.example` → `/DATA/AppData/homepage/config/services.yaml`.

### Phase 4 — Cut Over & Verify
1. Stop remaining CasaOS-managed containers (`docker stop $(docker ps -q)`).
   *(Note: If running `agy` remotely over Tailscale, avoid stopping `tailscale` until `infra-stack` is ready to recreate it immediately, or leave `tailscale` running and cut `infra-stack` over first.)*
2. Deploy stacks:
   ```bash
   /opt/stacks/scripts/03-deploy-stacks.sh
   ```
3. Run verification:
   ```bash
   /opt/stacks/scripts/04-verify-migration.sh
   ```
4. Post-cutover UI updates to remind/verify with the user:
   * Update root folders to `/data/Media/*` in `radarr`, `sonarr`, `lidarr`, `listenarr`, and `bazarr` so hardlinks/atomic moves operate across `/DATA:/data`.
   * Update download client hostnames in `*arr` apps to container DNS names on `arrstack` (e.g., `http://gluetun:8085` or `http://qbittorrent`? — note `qbittorrent` shares `gluetun`'s network namespace, so use `http://gluetun:8085` from other containers on `arrstack`!).

### Phase 5 — Decommission CasaOS (Only After User Confirms Everything Works)
1. Preview:
   ```bash
   /opt/stacks/scripts/05-decommission-casaos.sh
   ```
2. Only after user confirmation:
   ```bash
   /opt/stacks/scripts/05-decommission-casaos.sh --confirm
   ```
