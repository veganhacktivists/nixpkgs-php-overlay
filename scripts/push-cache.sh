#!/usr/bin/env bash
# Build the overlay's PHP for every branch, plus its Node.js (scripts/cache-targets.nix),
# and upload what cache.nixos.org does
# not have to the binary cache, signed. Run it after changing default.nix and
# BEFORE pushing that change: app deploys only download PHP that is already
# in the cache, anything else they compile.
#
#   scripts/push-cache.sh                 # php83 php84
#   BRANCHES="php83 php84 php85" scripts/push-cache.sh
#   BRANCHES= scripts/push-cache.sh       # Node.js only (no PHP to build)
#   scripts/push-cache.sh --check         # only verify the cache has everything
#
# Needs the signing key and a netrc with the upload login (the
# NIX_CACHE_UPLOAD_PASSWORD of the Coolify app):
#   ~/.config/nix-cache-veganhacktivists/secret-key
#   ~/.config/nix-cache-veganhacktivists/netrc
#     machine nix-cache.veganhacktivists.org login upload password <password>
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
cfg=${NIX_CACHE_CONFIG_DIR:-$HOME/.config/nix-cache-veganhacktivists}
KEY=${NIX_CACHE_SECRET_KEY:-$cfg/secret-key}
NETRC=${NIX_CACHE_NETRC:-$cfg/netrc}
CACHE=${NIX_CACHE_URL:-https://nix-cache.veganhacktivists.org}
BRANCHES=${BRANCHES-php83 php84}
# A second nixpkgs to evaluate against: the drv paths must not depend on the
# app's nixpkgsArchive, or no app would hit the cache. Default: 3movies' pin.
CHECK_REV=${CHECK_REV:-02c087f3fe673c9e317f206a627cb6b910336dbe}
check_only=false
[ "${1:-}" = "--check" ] && check_only=true

pin=$(sed -nE 's/^ *rev = "([0-9a-f]{40})";.*/\1/p' "$repo/default.nix" | head -1)
[ -n "$pin" ] || { echo "push-cache: no pin rev found in default.nix" >&2; exit 1; }

branches_nix="[ "
for b in $BRANCHES; do branches_nix+="\"$b\" "; done
branches_nix+="]"
drvs() {
  nix-instantiate --quiet "$repo/scripts/cache-targets.nix" \
    --arg nixpkgs "builtins.fetchTarball \"https://github.com/NixOS/nixpkgs/archive/$1.tar.gz\"" \
    --arg branches "$branches_nix" 2>/dev/null | sort
}

echo "push-cache: evaluating ${BRANCHES:-Node.js only} on the pin ($pin) and on $CHECK_REV"
a=$(drvs "$pin")
b=$(drvs "$CHECK_REV")
if [ "$a" != "$b" ]; then
  echo "push-cache: drv paths differ between nixpkgs revisions; the overlay leaks the app's nixpkgs into PHP:" >&2
  diff <(echo "$a") <(echo "$b") >&2 || true
  exit 1
fi

if ! $check_only; then
  echo "push-cache: building (this compiles PHP or Node.js and runs their tests when a version is new)"
  # shellcheck disable=SC2086
  nice -n 19 nix-build --no-out-link --cores 4 --max-jobs 2 $a >/dev/null
fi

outs=$(nix-store -q --outputs $a)
closure=$(nix-store -q --requisites $outs | sort -u)

# Only what cache.nixos.org lacks: our PHP builds and whatever depends on them.
missing=()
for p in $closure; do
  nix path-info --store https://cache.nixos.org "$p" >/dev/null 2>&1 || missing+=("$p")
done
echo "push-cache: ${#missing[@]} of $(echo "$closure" | wc -l) paths are not on cache.nixos.org"

if ! $check_only && [ ${#missing[@]} -gt 0 ]; then
  [ -r "$KEY" ] || { echo "push-cache: signing key $KEY not readable" >&2; exit 1; }
  [ -r "$NETRC" ] || { echo "push-cache: netrc $NETRC not readable" >&2; exit 1; }
  # With their whole closure: a binary cache refuses a path whose references it
  # does not hold itself, even when cache.nixos.org has them. Paths already in
  # the cache are skipped, so later bumps on the same pin upload only PHP.
  nix copy --option netrc-file "$NETRC" \
    --to "$CACHE?secret-key=$KEY&compression=zstd" "${missing[@]}"
fi

# Verify over the public URL, the way a Coolify build sees it: trusting every
# key the build image trusts (build-image/Dockerfile NIX_CACHE_KEY), so paths
# signed on another machine count as present.
pub=$(sed -nE 's/^ARG NIX_CACHE_KEY="?([^"]*)"?$/\1/p' "$repo/build-image/Dockerfile")
[ -n "$pub" ] || pub=$(nix key convert-secret-to-public <"$KEY" 2>/dev/null || true)
bad=0
for p in "${missing[@]}"; do
  # path-info alone only proves the path exists; verify also checks that it
  # carries a signature from one of the trusted keys.
  if ! nix store verify --store "$CACHE" --no-contents --sigs-needed 1 \
    ${pub:+--option trusted-public-keys "$pub"} "$p" >/dev/null 2>&1; then
    echo "push-cache: MISSING or unsigned on $CACHE: $p" >&2
    bad=1
  fi
done
[ $bad -eq 0 ] && echo "push-cache: all ${#missing[@]} paths are on $CACHE"
exit $bad
