# Nix binary cache for the prebuilt PHP of this overlay, served at
# https://nix-cache.veganhacktivists.org. See README.md in this directory.
FROM nginx:1.29-alpine

# The cache lives on a Coolify persistent volume mounted here. A fresh named
# volume inherits this directory's owner, so nginx can write uploads into it.
RUN mkdir -p /srv/nix-cache && chown nginx:nginx /srv/nix-cache

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY 40-nix-cache.sh /docker-entrypoint.d/40-nix-cache.sh
RUN chmod 755 /docker-entrypoint.d/40-nix-cache.sh

VOLUME /srv/nix-cache
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1/nix-cache-info >/dev/null || exit 1
