# Home Media & Server Stacks (`/opt/stacks`)

Curated Docker Compose stacks for `mediaserver` (`192.168.0.71`, Debian 13 `trixie`), replacing CasaOS with plain Docker Compose, unified `/DATA:/data` mounts for instant hardlinks/atomic moves, a shared `arrstack` network for container DNS, and Surfshark WireGuard VPN routing for torrent traffic.

See [`SERVER_AUDIT.md`](SERVER_AUDIT.md) for the pre-migration host audit and [`AGENT.md`](AGENT.md) for the step-by-step operations runbook when invoking `agy` CLI directly on `mediaserver`.

## Repository Layout

```text
/opt/stacks/
├── AGENT.md                         # Operations & safety runbook for `agy` CLI on mediaserver
├── README.md                        # Overview, port map, and migration guide
├── SERVER_AUDIT.md                  # Pre-migration audit and finalized decisions
├── arr-stack/
│   ├── compose.yml                  # Media, ARR, downloaders, Surfshark VPN, dashboard
│   ├── .env.example                 # Surfshark WireGuard, Recyclarr, slusk, Libraseer, Homepage
│   ├── recyclarr/recyclarr.yml.example
│   ├── slusk/config.toml.example
│   └── homepage/services.yaml.example
├── infra-stack/
│   ├── compose.yml                  # nginxproxymanager, cloudflared, tailscale, dockhand
│   └── .env.example
├── apps-stack/
│   ├── compose.yml                  # immich, home-assistant, vaultwarden, actualbudget, open-webui, obsidian, dsh-harness
│   └── .env.example
└── scripts/
    ├── 01-preflight-backup.sh       # Snapshot AppData, CasaOS compose files, anonymous volumes
    ├── 02-unify-storage.sh          # Merge /mnt/DATA/Media -> /DATA/Media, fix placeholder paths
    ├── 03-deploy-stacks.sh          # Create `arrstack` network, validate & start all 3 stacks
    ├── 04-verify-migration.sh       # Verify DNS, VPN egress IP, hardlink filesystem, and mounts
    └── 05-decommission-casaos.sh    # Stop & disable CasaOS services after verification (--confirm)
```

## Service & Port Map

### `arr-stack`
| Category | Service | Port(s) | Notes |
|---|---|---|---|
| VPN / Torrents | `gluetun` + `qbittorrent` | `8085`, `6881` | Surfshark WireGuard; `qbittorrent` shares `gluetun` netns |
| Downloaders | `prowlarr`, `flaresolverr`, `sabnzbd`, `rdt-client`, `decypharr` | `9696`, `8191`, `8282`, `6500`, `8283` | Unified `/DATA:/data` mount |
| Video & Requests | `radarr`, `sonarr`, `bazarr`, `seerr`, `jellyfin` | `7878`, `8989`, `6767`, `5056`, `8097` | Jellyfin preserves `/Media` & `/stream` |
| Music | `lidarr`, `navidrome`, `droppedneedle`, `slskd`, `slusk` | `8686`, `4533`, `8688`, `5030`/`50300`, `9090`/`2234` | `slusk` bundles `slusk-postgres` |
| Books & Audio | `audiobookshelf`, `listenarr`, `kavita`, `shelfmark`, `libraseer`, `athenaeum` | `13378`, `4545`, `5150`, `8084`, `8484`, `8741` | — |
| Automation & UI | `recyclarr`, `cleanuparr`, `newtarr`, `homepage` | `7982`, `11011`, `9705`, `3000` | `newtarr` replaces archived Huntarr |

### `infra-stack` & `apps-stack`
- **`infra-stack`:** `nginxproxymanager` (`80`, `81`, `443`), `cloudflared` (`host`), `tailscale` (`host`), `dockhand` (`3003`)
- **`apps-stack`:** `immich-*` (`2283`), `home-assistant` (`host`), `vaultwarden` (`8086`), `actualbudget` (`5006`), `big-bear-open-webui` (`8087`), `obsidian` (`15323`/`15324`), `dsh-harness` (`3080`)

## Important Notes Before Cutover

1. **Surfshark WireGuard (`gluetun`) & Internal DNS for qBittorrent:**
   - In Surfshark Dashboard → **VPN → Manual Setup → Desktop or mobile → WireGuard → I don't have a keypair → Generate**, copy your **Private Key** into `arr-stack/.env` as `SURFSHARK_WIREGUARD_PRIVATE_KEY`.
   - Because `qbittorrent` shares `gluetun`'s network namespace (`network_mode: service:gluetun`), other containers on `arrstack` reach qBittorrent at **`http://gluetun:8085`** (not `http://qbittorrent:8085`).
   - After starting `arr-stack`, verify VPN egress with: `docker exec gluetun wget -qO- https://ipinfo.io/ip`
2. **Immich Postgres Credentials:**
   - Before replacing `immich-*`, check `/var/lib/casaos/apps/big-bear-immich/docker-compose.yml` and put the exact existing `DB_USERNAME`, `DB_PASSWORD`, and `DB_DATABASE_NAME` into `apps-stack/.env`.
3. **ARR Root Folders (One-Time UI Update):**
   - Because `/DATA` now mounts uniformly to `/data`, update root folders in:
     - `radarr`: `/data/movies` → `/data/Media/Movies`
     - `sonarr`: `/data/tv` → `/data/Media/TV Shows`
     - `lidarr`: `/data/music` → `/data/Media/Music`
     - `listenarr`: `/data/audiobooks` → `/data/Media/Audiobooks`
     - `bazarr`: map `/data/Media/Movies` and `/data/Media/TV Shows`
4. **Coexistence Caveats (Evaluating Overlapping Apps):**
   - **Soulseek (`slusk` vs `slskd`):** Soulseek kicks off duplicate logins on the same account. Either use separate Soulseek accounts, set `backend = "slskd"` in `slusk` (`config.toml`), or drive `droppedneedle` via `sabnzbd` while testing `slusk` natively.
   - **Music (`droppedneedle` vs `lidarr`) & Books (`athenaeum` vs `listenarr`):** Leave automatic folder organization/renaming disabled on the trial app while evaluating so two apps don't move files out from under each other.
   - **NewtArr vs Huntarr:** Upstream `plexguide/huntarr.io` was archived following security/telemetry issues; `newtarr` (`ghcr.io/elfhosted/newtarr:latest`) is the maintained clean v6.6.3 fork.

## Migration Steps on `mediaserver`

```bash
# 1. Clone repo to /opt/stacks
sudo git clone https://github.com/wrvines/arrproject.git /opt/stacks
sudo chown -R $USER:$USER /opt/stacks
cd /opt/stacks

# 2. Backup existing CasaOS configs & anonymous volumes
./scripts/01-preflight-backup.sh

# 3. Preview and execute storage unification
./scripts/02-unify-storage.sh --dry-run
./scripts/02-unify-storage.sh

# 4. Configure environment & templates
cp infra-stack/.env.example infra-stack/.env
cp apps-stack/.env.example apps-stack/.env
cp arr-stack/.env.example arr-stack/.env
cp arr-stack/slusk/config.toml.example /DATA/AppData/slusk/config/config.toml
cp arr-stack/recyclarr/recyclarr.yml.example /DATA/AppData/recyclarr/config/recyclarr.yml
cp arr-stack/homepage/services.yaml.example /DATA/AppData/homepage/config/services.yaml
# Edit .env files, config.toml, and recyclarr.yml with your keys/passwords

# 5. Stop CasaOS-managed containers, then deploy & verify clean stacks
docker stop $(docker ps -q)
./scripts/03-deploy-stacks.sh
./scripts/04-verify-migration.sh

# 6. Once verified (and after testing a reboot), stop/disable CasaOS
./scripts/05-decommission-casaos.sh --confirm
```
