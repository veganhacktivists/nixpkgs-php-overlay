#!/bin/sh
# Runs from the nginx image's entrypoint before nginx starts.
set -eu

: "${NIX_CACHE_UPLOAD_USER:=upload}"
if [ -z "${NIX_CACHE_UPLOAD_PASSWORD:-}" ]; then
  echo "40-nix-cache: NIX_CACHE_UPLOAD_PASSWORD is not set; refusing to start without upload auth" >&2
  exit 1
fi

# Uploads (PUT) need this login; downloads are public. The password only
# guards the disk: clients accept nothing that lacks a valid signature from
# the key whose public half is in build-image/Dockerfile.
umask 027
printf '%s:{PLAIN}%s\n' "$NIX_CACHE_UPLOAD_USER" "$NIX_CACHE_UPLOAD_PASSWORD" > /etc/nginx/upload.htpasswd
chown root:nginx /etc/nginx/upload.htpasswd
chmod 640 /etc/nginx/upload.htpasswd

# Uploads are written here first and then moved into place, so the temp dir
# must be on the same volume.
mkdir -p /srv/nix-cache/.tmp
chown nginx:nginx /srv/nix-cache /srv/nix-cache/.tmp

# Priority 41 puts this cache right after cache.nixos.org (40), which serves
# everything except our PHP builds.
if [ ! -f /srv/nix-cache/nix-cache-info ]; then
  printf 'StoreDir: /nix/store\nWantMassQuery: 1\nPriority: 41\n' > /srv/nix-cache/nix-cache-info
  chown nginx:nginx /srv/nix-cache/nix-cache-info
fi
