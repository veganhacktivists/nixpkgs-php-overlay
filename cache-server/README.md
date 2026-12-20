# nix-cache.veganhacktivists.org

A plain Nix binary cache for the PHP this overlay builds. nginx serves the
files to anyone (GET/HEAD) and accepts uploads (PUT) with a login. Nothing can
be deleted over HTTP.

The upload login only protects the disk. Nix accepts a path from this cache
only when it is signed by a key listed in `NIX_CACHE_KEY` in
`../build-image/Dockerfile`: `nix-cache.veganhacktivists.org-1` (workstation)
or `nix-cache.veganhacktivists.org-laptop-1` (laptop). Each secret half stays
on its machine (default `~/.config/nix-cache-veganhacktivists/secret-key`, used
by `scripts/push-cache.sh`). Whoever holds one can make every Coolify PHP or
Node.js build run their binaries, so keep them off servers and out of CI. Nix
secret keys have no passphrase: if a machine is lost, remove its key from the
Dockerfile, build and push the image under the next `-N` tag and point the
apps' `buildImage` at it.

## Coolify setup

1. New Resource -> Public Repository ->
   `https://github.com/veganhacktivists/nixpkgs-php-overlay`, branch `main`.
2. Build Pack: Dockerfile. Base Directory: `/cache-server`.
   Dockerfile Location: `/Dockerfile`. Ports Exposes: `80`.
3. Domains: `https://nix-cache.veganhacktivists.org`.
4. Environment Variables: `NIX_CACHE_UPLOAD_PASSWORD` = the password in
   `~/.config/nix-cache-veganhacktivists/upload-password` (uncheck
   "Available at Buildtime"). Optional: `NIX_CACHE_UPLOAD_USER` (default
   `upload`). The container refuses to start without the password.
5. Configuration -> Persistent Storage -> add a volume with destination
   `/srv/nix-cache`. Without it every redeploy empties the cache and the next
   app deploys compile PHP again.
6. Health check path: `/nix-cache-info`.
7. Watch Paths `cache-server/**`, if your Coolify version shows the field
   (not under Advanced in 4.7). A Public Repository app only redeploys on push
   when a GitHub webhook is added by hand, so without one this can be skipped:
   overlay bumps never redeploy the cache.

Behind Cloudflare: uploads are single requests per NAR (tens of MB for PHP),
under the 100 MB request limit of the free plan. Keep
`/.well-known/acme-challenge/*` out of any HTTP->HTTPS redirect rule, or
Traefik cannot renew the certificate.

## Check

    curl -s https://nix-cache.veganhacktivists.org/nix-cache-info
    curl -s -o /dev/null -w '%{http_code}\n' -X PUT --data x https://nix-cache.veganhacktivists.org/x.narinfo   # 401
    scripts/push-cache.sh --check
