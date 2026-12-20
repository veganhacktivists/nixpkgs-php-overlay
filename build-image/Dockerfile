# Nixpacks build image for the apps that use this overlay.
#
# Nixpacks installs the Nix packages right after FROM, before any
# nixpacks.toml variable applies, so the cache has to be configured in the
# image itself. This is Nixpacks' own default base image plus our binary cache;
# an app opts in with one line at the top of its nixpacks.toml:
#
#   buildImage = 'registry.veganhacktivists.org/nixpacks-php:ubuntu-1745885067-2'
#
# The base tag is the one Nixpacks v1.41.0 (the last release, used by Coolify)
# defaults to. Build and push on a host that is logged in to the registry (the
# Coolify hosts are). Bump the -N suffix whenever this file changes: hosts keep
# a cached copy of an existing tag and would not see the change.
#
#   docker build -t registry.veganhacktivists.org/nixpacks-php:ubuntu-1745885067-2 build-image
#   docker push registry.veganhacktivists.org/nixpacks-php:ubuntu-1745885067-2
ARG NIXPACKS_BASE=ghcr.io/railwayapp/nixpacks:ubuntu-1745885067
FROM ${NIXPACKS_BASE}

ARG NIX_CACHE_URL=https://nix-cache.veganhacktivists.org
# Every key allowed to sign uploads, space-separated: the workstation key (-1)
# and the laptop key (-laptop-1). To revoke one, drop it here and bump the tag.
ARG NIX_CACHE_KEY="nix-cache.veganhacktivists.org-1:UuO8UlumDSiFzvKs06tVtWAewyuqcKFkOnmgocxmwhc= nix-cache.veganhacktivists.org-laptop-1:8GXrRzYjP/6J10Lg4RoAVYNXI6KOY+zmj8q7Z0AbPGk="

# The Determinate installer's nix.conf includes nix.custom.conf for local
# settings. Builds run as root without a daemon, so these apply directly.
# cache.nixos.org stays first; Nix only accepts paths signed by a trusted key.
RUN printf '%s\n' \
      "extra-substituters = ${NIX_CACHE_URL}" \
      "extra-trusted-public-keys = ${NIX_CACHE_KEY}" \
      >> /etc/nix/nix.custom.conf \
 && nix config show | grep -E '^(substituters|trusted-public-keys) ='
