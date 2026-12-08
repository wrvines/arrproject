# Media Server Audit & Migration Plan (`192.168.0.71`)

> **Audit Date:** 2026-12-06  
> **Host:** `mediaserver` (`192.168.0.71`)  
> **Goal:** Migrate off CasaOS to clean, plain-Debian Docker Compose stacks with a unified `/DATA` media/download layout, zero data/media loss, and no OS wipe/reinstall.

---

## 1. System & Storage Overview

- **OS:** Debian GNU/Linux 13 (`trixie`), kernel `6.12.118+deb13-amd64` (`x86_64`)
- **Memory:** 15 GiB RAM (~7.5 GiB available), 15 GiB Swap
- **Disk:** Single 441 GiB NVMe root partition (`/dev/nvme0n1p2`, `ext4`, 195 GiB used / 225 GiB free)
  - `/boot/efi`: `/dev/nvme0n1p1` (975M, `vfat`)
  - No external drives or network mounts in `/etc/fstab`
- **Docker:** `29.10.1`, Docker Compose `v5.8.1`
- **File Sharing:** Samba (`smbd`) is active; NFS (`nfs-server`) is inactive
- **CasaOS:** Running 6 systemd services (`casaos`, `casaos-gateway`, `casaos-app-management`, `casaos-local-storage`, `casaos-message-bus`, `casaos-user-service`), with app compose files stored under `/var/lib/casaos/apps/*/docker-compose.yml`

---

## 2. Media & Data Footprint

Media is currently split across **two separate directories** on the same root filesystem (not symlinked):

### `/DATA/Media`
| Folder | Size | Used By |
|---|---|---|
| `Audiobooks` | **83G** | `audiobookshelf`, `listenarr`, `shelfmark` |
| `audiobooks` | 4.0K | *(empty lowercase duplicate)* |
| `Movies` | **30G** | `bazarr` |
| `TV Shows` | **1.8G** | `bazarr` |
| `Comics` | **1.8G** | `kavita` |
| `Books` | **1.2G** | `audiobookshelf`, `kavita`, `shelfmark` |
| `Podcasts` | 16K | `audiobookshelf` |
| `Music` | 4.0K | `lidarr`, `Navidrome` |
| `Manga` | 4.0K | `kavita` |
| `Stream` | 4.0K | `jellyfin` |

### `/mnt/DATA/Media` *(separate directory, not a symlink)*
| Folder | Size | Used By |
|---|---|---|
| `Movies` | **9.1G** | `radarr`, `jellyfin`, `decypharr` |
| `TV Shows` | **929M** | `sonarr`, `jellyfin`, `decypharr` |
| `Music` | 12K | `jellyfin`, `decypharr` |
| `Steam` | 4.0K | — |
| `mnt` | 4.0K | — |

### Other Data Directories
- `/DATA/Downloads`: **3.5G**
- `/DATA/AppData`: **4.1G** (persistent container configs/databases)
- `/path/to/data`: **168M** *(literal placeholder path used by `Navidrome` -> `/data`)*
- `/path/to/stream`: **12K** *(literal placeholder path used by `jellyfin` -> `/data/stream`)*

---

## 3. Current Docker Container Inventory

### Media, ARR & Books/Audiobooks
| Container | Image | Status | Ports | NetworkMode | Mounts (Host -> Container) | Env Highlights |
|---|---|---|---|---|---|---|
| `prowlarr` | `linuxserver/prowlarr:2.3.5` | running | `9696->9696` | `bridge` | `/DATA/AppData/prowlarr/config -> /config`, `/DATA/Downloads -> /data/downloads`, `/DATA/backup -> /data/backup` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `radarr` | `linuxserver/radarr:latest` | running | `7878->7878` | `bridge` | `/DATA/AppData/radarr/config -> /config`, `/DATA/Downloads -> /data/downloads`, `/mnt/DATA/Media/Movies -> /data/movies` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `sonarr` | `linuxserver/sonarr:latest` | running | `8989->8989` | `bridge` | `/DATA/AppData/sonarr/config -> /config`, `/DATA/Downloads -> /data/downloads`, `/mnt/DATA/Media/TV Shows -> /data/tv` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `lidarr` | `lscr.io/linuxserver/lidarr:develop` | running | `8686->8686` | `bridge` | `/DATA/AppData/lidarr/config -> /config`, `/DATA/Downloads -> /data/downloads`, `/DATA/Media/Music -> /data/music` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `bazarr` | `linuxserver/bazarr:latest` | running | `6767->6767` | `bridge` | `/DATA/AppData/bazarr/config -> /config`, `/DATA/Media/Movies -> /data/movies`, `/DATA/Media/TV Shows -> /data/tv` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `listenarr` | `ghcr.io/listenarrs/listenarr:canary` | running | `4545->4545` | `bridge` | `/DATA/AppData/listenarr/app/config -> /app/config`, `/DATA/Media/Audiobooks -> /data/audiobooks`, `/DATA/Downloads -> /data/downloads` | `PUID=1000`, `PGID=1000`, `UMASK=022` |
| `seerr` | `seerr/seerr:latest` | running | `5056->5055` | `bridge` | `/DATA/AppData/big-bear-seerr/config -> /app/config` | `TZ=America/Denver` |
| `audiobookshelf` | `ghcr.io/advplyr/audiobookshelf:2.35.0` | running | `13378->80` | `audiobookshelf_default` | `/DATA/AppData/audiobookshelf/{config,metadata}`, `/DATA/Media/{Audiobooks,Books,Podcasts}` | — |
| `kavita` | `jvmilazz0/kavita:0.8.8` | running | `5150->5000` | `bridge` | `/DATA/AppData/kavita/config -> /kavita/config`, `/DATA/Media/{Books,Comics,Manga}` | `TZ=America/Denver` |
| `shelfmark` | `ghcr.io/calibrain/shelfmark:latest` | running | `8084->8084` | `bridge` | `/DATA/AppData/shelfmark/config -> /config`, `/DATA/Media/{Audiobooks,Books}`, `/DATA/Downloads -> /data/downloads` | `PUID=1000`, `PGID=1000` |
| `jellyfin` | `linuxserver/jellyfin:latest` | running | `8097->8096`, `8921->8920`, `7359`, `1901->1900` | `bridge` | `/DATA/AppData/jellyfin/config -> /config`, `/mnt/DATA/Media -> /Media`, `/DATA/Media/Stream -> /stream`, `/path/to/stream -> /data/stream`, `/opt/vc/lib -> /opt/vc/lib` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `Navidrome` | `deluan/navidrome:latest` | running | `4533->4533` | `bridge` | `/path/to/data -> /data`, `/DATA/Media/Music -> /music` | — |

### Downloaders, Indexers & Debrid
| Container | Image | Status | Ports | NetworkMode | Mounts (Host -> Container) | Env Highlights |
|---|---|---|---|---|---|---|
| `qbittorrent` | `lscr.io/linuxserver/qbittorrent:latest` | running | `8085->8085`, `6881->6881/tcp+udp` | `bridge` | `/DATA/AppData/qbittorrent/config -> /config`, `/DATA/Downloads -> /data/downloads` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `sabnzbd` | `linuxserver/sabnzbd:latest` | running | `8282->8080` | `bridge` | `/DATA/AppData/sabnzbd/config -> /config`, `/DATA/Downloads -> /data/downloads`, `/DATA/Downloads/incomplete -> /data/incomplete-downloads` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver` |
| `rdt-client` | `rogerfar/rdtclient:latest` | running | `6500->6500` | `bridge` | `/DATA/AppData/rdt-client/db -> /data/db`, `/DATA/Downloads -> /data/downloads` | `PUID=1000`, `PGID=1000` |
| `decypharr` | `cy01/blackhole:latest` | running | `8283->8282` | `bridge` | `/DATA/AppData/decypharr/config -> /app`, `/mnt/DATA/Media -> /mnt:rshared`, `/DATA/Downloads -> /data/downloads` | `PUID=1000`, `PGID=1000` |
| `flaresolverr` | `ghcr.io/flaresolverr/flaresolverr:latest` | running | `8191->8191` | `bridge` | Anonymous Docker volume `-> /config` | `PUID=1000`, `PGID=1000`, `TZ=America/Denver`, `UMASK=002` |

### Infrastructure & Non-ARR Apps
| Container | Image | Status | Ports | NetworkMode | Key Mounts |
|---|---|---|---|---|---|
| `nginxproxymanager` | `jc21/nginx-proxy-manager:latest` | running | `80`, `81`, `443` | `bridge` | `/DATA/AppData/nginxproxymanager/{data,etc/letsencrypt}` |
| `cloudflared` | `wisdomsky/cloudflared-web:latest` | running | `14333` | `host` | `/DATA/AppData/casaos-cloudflared/config -> /config`, anonymous volume `-> /root/.cloudflared` |
| `tailscale` | `tailscale/tailscale:v1.98.3` | running | — | `host` | `/DATA/AppData/tailscale -> /var/lib/tailscale` |
| `dockhand` | `fnsys/dockhand:latest` | running | `3003->3000` | `big-bear-dockhand_default` | `/DATA/AppData/big-bear-dockhand/data -> /app/data`, `/var/run/docker.sock` |
| `immich-server` | `ghcr.io/immich-app/immich-server:v2.7.2` | running | `2283->2283` | `big-bear-immich_big_bear_immich_network` | `/DATA/AppData/big-bear-immich/upload -> /usr/src/app/upload`, anonymous volume `-> /data` |
| `immich-machine-learning` | `ghcr.io/immich-app/immich-machine-learning:v2.7.2` | running | — | `big-bear-immich_big_bear_immich_network` | `/DATA/AppData/big-bear-immich/model-cache -> /cache` |
| `immich-postgres` | `ghcr.io/immich-app/postgres:14-vectorchord0.3.0-pgvectors0.2.0` | running | — | `big-bear-immich_big_bear_immich_network` | `/DATA/AppData/big-bear-immich/pgdata -> /var/lib/postgresql/data` |
| `immich-redis` | `redis:6.2.20-alpine` | running | — | `big-bear-immich_big_bear_immich_network` | Anonymous volume `-> /data` |
| `home-assistant` | `ghcr.io/home-assistant/home-assistant:2026.5.1` | running | — | `host` | `/DATA/AppData/big-bear-home-assistant/config -> /config`, `/etc/localtime`, `/run/dbus` |
| `vaultwarden` | `vaultwarden/server:latest` | running | `8086->80` | `bridge` | `/DATA/AppData/vaultwarden/data -> /data` |
| `actualbudget` | `actualbudget/actual-server:latest` | running | `5006->5006` | `bridge` | `/DATA/AppData/actual-data -> /data` |
| `big-bear-open-webui` | `ghcr.io/open-webui/open-webui:latest` | running | `8087->8080` | `bridge` | `/DATA/AppData/big-bear-open-webui/data -> /app/backend/data` |
| `obsidian` | `lscr.io/linuxserver/obsidian:latest` | running | `15323->3000`, `15324->3001` | `bridge` | `/DATA/AppData/obsidian/config -> /config` *(no compose label)* |
| `dsh-harness` | `ghcr.io/smanx/deepseek-harness:latest` | running | `3080->3080` | `dsh-harness_default` | `/DATA/AppData/dsh-harness -> /root/.dsh` |

### Dead / Unused Containers
- `Lazylibrarian` (`linuxserver/lazylibrarian:latest`, port `5299`) — `Created` (not running)
- `dispatcharr` (`ghcr.io/dispatcharr/dispatcharr:latest`, port `9191`) — `Created`
- `dispatcharr-old` (`ghcr.io/dispatcharr/dispatcharr:latest`, port `9191`) — `Created`
- `threadfin` (`fyb3roptik/threadfin:latest`, port `34400`) — `Exited (137)` 4 months ago

---

## 4. Key Issues to Fix During Rebuild

1. **Default `bridge` network everywhere:** Almost all ARR and media containers run on Docker's default `bridge` network instead of a shared user-defined bridge network (`arrstack` exists but is unused), preventing container-name DNS resolution.
2. **Broken hardlinks / atomic moves:** `radarr`, `sonarr`, `lidarr`, and `listenarr` mount Downloads and Media as separate bind mounts, forcing full file copies instead of instant hardlinks/atomic moves.
3. **Split media roots:** `radarr`/`sonarr`/`jellyfin`/`decypharr` point to `/mnt/DATA/Media`, whereas `bazarr`/`audiobookshelf`/`lidarr`/`listenarr`/`kavita`/`shelfmark`/`Navidrome` point to `/DATA/Media`.
4. **Placeholder & anonymous mounts:** `/path/to/data` (Navidrome), `/path/to/stream` (Jellyfin), and anonymous Docker volumes on `flaresolverr`, `cloudflared`, `immich-server`, and `immich-redis`.
5. **Global environment leak:** `OPENAI_API_KEY` is injected into nearly every container's environment.

---

## 5. Migration Plan (In-Place, Zero Wipe, Zero Media Loss)

### Decisions Status
- [x] **Merge `/mnt/DATA/Media` into `/DATA/Media`:** Approved. Standardize on unified `/DATA:/data` mounts for hardlinks/atomic moves.
- [x] **Curate keep/drop list for non-ARR & dead apps:** Keep all running infra & personal apps in [`infra-stack`](infra-stack/compose.yml) and [`apps-stack`](apps-stack/compose.yml); drop dead containers (`Lazylibrarian`, `dispatcharr`, `dispatcharr-old`, `threadfin`).
- [x] **Finalize ARR stack & additions:** Keep all existing ARR/media/downloader apps plus `gluetun` (Surfshark WireGuard for `qbittorrent`), `recyclarr` v9, `cleanuparr`, `newtarr` (clean Huntarr v6.6.3 fork), `homepage`, `droppedneedle` (+ `slskd`), `slusk` (+ `slusk-postgres`), `libraseer`, and `athenaeum` in [`arr-stack`](arr-stack/compose.yml).
- [x] **Choose Compose directory location:** `/opt/stacks` (`arr-stack/`, `infra-stack/`, `apps-stack/`).

### Execution Phases
1. **Backup:** Run [`scripts/01-preflight-backup.sh`](scripts/01-preflight-backup.sh) to snapshot `/DATA/AppData`, `/var/lib/casaos/apps`, `/path/to/data`, and anonymous Docker volumes.
2. **Unify Storage Paths:** Run [`scripts/02-unify-storage.sh`](scripts/02-unify-storage.sh) (supports `--dry-run`) to merge `/mnt/DATA/Media/{Movies,TV Shows,Music}` into `/DATA/Media/`, remove empty lowercase `/DATA/Media/audiobooks`, and copy `/path/to/data` into `/DATA/AppData/navidrome/data`.
3. **Prepare `/opt/stacks`:** Clone/sync this repo to `/opt/stacks`, copy each `.env.example` to `.env`, configure Surfshark WireGuard + `slusk/config.toml` + `recyclarr.yml`.
4. **Cut Over & Verify:** Stop CasaOS-managed containers, run [`scripts/03-deploy-stacks.sh`](scripts/03-deploy-stacks.sh), update ARR root folders to `/data/Media/*` for atomic moves, and verify web UIs & VPN IP.
5. **Decommission CasaOS:** Stop, disable, and uninstall CasaOS services once all containers are verified under plain Docker Compose (and Dockhand).
