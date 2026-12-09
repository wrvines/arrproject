#!/usr/bin/env bash
set -euo pipefail

# Phase 2: Unify /mnt/DATA/Media into /DATA/Media, remove empty lowercase
# duplicate /DATA/Media/audiobooks, move /path/to/data -> /DATA/AppData/navidrome/data,
# and pre-create AppData & Download directories with UID/GID 1000:1000.
#
# Usage:
#   ./scripts/02-unify-storage.sh --dry-run
#   ./scripts/02-unify-storage.sh

DRY_RUN=0
if [[ "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=1
  echo "==> DRY-RUN MODE (no filesystem changes will be made)"
fi

run() {
  echo "+ $*"
  if [[ "$DRY_RUN" -eq 0 ]]; then
    "$@"
  fi
}

echo "==> Step 1: Ensure unified /DATA/Media and /DATA/Downloads directories exist"
for dir in \
  /DATA/Media/Movies \
  "/DATA/Media/TV Shows" \
  /DATA/Media/Music \
  /DATA/Media/Audiobooks \
  /DATA/Media/Books \
  /DATA/Media/Comics \
  /DATA/Media/Manga \
  /DATA/Media/Podcasts \
  /DATA/Media/Stream \
  /DATA/Downloads/incomplete \
  /DATA/Downloads/imports \
  /DATA/Downloads/slusk \
  /DATA/Downloads/slskd/complete \
  /DATA/AppData/gluetun \
  /DATA/AppData/flaresolverr/config \
  /DATA/AppData/navidrome/data \
  /DATA/AppData/droppedneedle/config \
  /DATA/AppData/droppedneedle/cache \
  /DATA/AppData/droppedneedle/plugins \
  /DATA/AppData/slskd/config \
  /DATA/AppData/slusk/config \
  /DATA/AppData/slusk/pgdata \
  /DATA/AppData/libraseer/config \
  /DATA/AppData/athenaeum/data \
  /DATA/AppData/recyclarr/config \
  /DATA/AppData/cleanuparr/config \
  /DATA/AppData/newtarr/config \
  /DATA/AppData/homepage/config \
  /DATA/AppData/casaos-cloudflared/dot-cloudflared \
  /DATA/AppData/big-bear-immich/data \
  /DATA/AppData/big-bear-immich/redis; do
  run mkdir -p "$dir"
done

echo "==> Step 2: Merge /mnt/DATA/Media/{Movies,TV Shows,Music} into /DATA/Media/"
for folder in "Movies" "TV Shows" "Music"; do
  src="/mnt/DATA/Media/$folder"
  dst="/DATA/Media/$folder"
  if [[ -d "$src" ]]; then
    echo "    Merging $src -> $dst"
    if [[ "$DRY_RUN" -eq 1 ]]; then
      rsync -avhn --remove-source-files "$src/" "$dst/"
    else
      rsync -avh --remove-source-files "$src/" "$dst/"
      find "$src" -type d -empty -delete || true
    fi
  fi
done

echo "==> Step 3: Remove empty lowercase /DATA/Media/audiobooks (preserve 83G Audiobooks)"
if [[ -d /DATA/Media/audiobooks ]]; then
  if [[ -z "$(ls -A /DATA/Media/audiobooks)" ]]; then
    run rmdir /DATA/Media/audiobooks
  else
    echo "    WARNING: /DATA/Media/audiobooks is NOT empty; skipping removal."
  fi
fi

echo "==> Step 4: Migrate Navidrome /path/to/data -> /DATA/AppData/navidrome/data"
if [[ -d /path/to/data ]]; then
  if [[ "$DRY_RUN" -eq 1 ]]; then
    rsync -avhn /path/to/data/ /DATA/AppData/navidrome/data/
  else
    rsync -avh /path/to/data/ /DATA/AppData/navidrome/data/
    echo "    Navidrome data copied. Verify Navidrome works before removing /path/to."
  fi
fi

echo "==> Step 5: Set ownership (1000:1000) on newly created AppData & Downloads dirs"
for target in \
  /DATA/AppData/navidrome \
  /DATA/AppData/flaresolverr \
  /DATA/AppData/droppedneedle \
  /DATA/AppData/slskd \
  /DATA/AppData/slusk/config \
  /DATA/AppData/libraseer \
  /DATA/AppData/athenaeum \
  /DATA/AppData/recyclarr \
  /DATA/AppData/cleanuparr \
  /DATA/AppData/newtarr \
  /DATA/AppData/homepage \
  /DATA/Downloads; do
  if [[ -d "$target" ]]; then
    run chown -R 1000:1000 "$target"
  fi
done

echo "==> Storage unification step finished."
