# PHP overlay for Nixpacks/Coolify apps, loaded through `nixOverlays`.
#
# PHP comes from ONE pinned nixpkgs revision (`pin` below), not from the app's
# own `nixpkgsArchive`. Every app therefore resolves to the same PHP
# derivations, whatever nixpkgs it pins itself. Those derivations are built
# once and served from https://nix-cache.veganhacktivists.org (cache-server/),
# and the Nixpacks build image in build-image/ points Nix at that cache, so a
# Coolify deploy downloads PHP instead of compiling it. Node.js 22 and 24
# (nodejs_XX, nodejs-slim_XX, corepack_XX) come from the same pin the same way;
# nginx and the rest still come from the app's own nixpkgs.
#
# To ship a PHP security release before nixpkgs has it: put the new version
# and the SHA-256 that php.net publishes for the .tar.bz2
# (https://www.php.net/releases/?json&version=8.4) into `targets`, then run
# scripts/push-cache.sh. It builds every branch and uploads it to the cache.
# Push this repo only after that, or app deploys compile PHP themselves.
#
# Once nixpkgs has the fixed versions: move `pin` to a nixos-26.11 revision that
# carries them (cache.nixos.org then has PHP already) and empty `targets`.
final: prev:

let
  pin = {
    # nixos-26.11, 2026-12-15. PHP 8.3.37, 8.4.28, 8.5.13, 8.6.0.
    rev = "1a164748c5d5451df848db85587cb879247d700a";
    # nix-prefetch-url --unpack https://github.com/NixOS/nixpkgs/archive/<rev>.tar.gz
    sha256 = "1h3shra99b1ncy6byn5sfz7i3rp6qm346rymrf7g7z3iv1g0vds8";
  };

  # Fixed config and no overlays: the PHP derivations must not depend on
  # anything the app sets, or every app would miss the cache.
  pinned = import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/${pin.rev}.tar.gz";
    inherit (pin) sha256;
  }) {
    localSystem = prev.stdenv.buildPlatform.system;
    config = { };
    overlays = [ ];
  };

  inherit (pinned) lib;

  # Branches taken from the pin. phpXXPackages and phpXXExtensions follow
  # automatically, because nixpkgs defines them through phpXX.
  branches = [
    "php83"
    "php84"
    "php85"
    "php86"
  ];

  # Security bumps ahead of the pin, e.g.
  #   php84 = { version = "8.4.28"; sha256 = "<hex sha256 of the .tar.bz2>"; };
  # 2026-12-17 security release.
  targets = {
    php83 = {
      version = "8.3.38";
      sha256 = "c0853c44dcd8e92ac47cba9083bd8543dee757256d35ffd90781f00bf42835c7";
    };
    php84 = {
      version = "8.4.29";
      sha256 = "789510506f9157b67c848c9f1674d72fcfcb34aede80e18660d33669e4daf9f7";
    };
    php85 = {
      version = "8.5.14";
      sha256 = "594630390311b5a5414c10976290c1c7ccc89dfd6527ea8ca9287b6643093c55";
    };
    php86 = {
      version = "8.6.1";
      sha256 = "852d0ef985a1aec95c89c68be9c1a09f7c0d1f87f1305984c0441d3a098b2808";
    };
  };

  bump =
    name:
    { version, sha256 }:
    let
      orig = pinned.${name};
    in
    # Never downgrade: once the pin has caught up (or passed) this version, the
    # target is a no-op and the pinned PHP from cache.nixos.org is used as is.
    if lib.versionOlder orig.version version then
      (orig.override {
        # Applies to the extension set built for this PHP. Kept through the
        # overrideAttrs below, which rebuilds PHP with the same arguments.
        packageOverrides =
          pfinal: pprev:
          let
            # Resource-limit tests (memory_limit bailouts, deep recursion) fail
            # inside the Coolify build container but pass on a normal host.
            # Drop just these files and keep the rest of each extension's suite.
            dropTests =
              ext: files:
              pprev.extensions.${ext}.overrideAttrs (old: {
                preCheck =
                  (old.preCheck or "")
                  + ''
                    find . \( ${lib.concatMapStringsSep " -o " (f: "-name ${f}") files} \) -delete
                  '';
              });
          in
          {
            extensions = pprev.extensions // {
              filter = dropTests "filter" [
                "oom_filter_default_encoded.phpt"
                "oom_filter_input.phpt"
                "oom_filter_input_array.phpt"
              ];
              # iconv_substr() leak on memory_limit bailout (8.4.28 on Coolify).
              iconv = dropTests "iconv" [ "gh17399_substr.phpt" ];
              # Stack overflow on a deeply nested document (8.4.28 on Coolify).
              dom = dropTests "dom" [ "gh23116.phpt" ];
            };
          };
      }).overrideAttrs
        (old: {
          inherit version;
          src = pinned.fetchurl {
            url = "https://www.php.net/distributions/php-${version}.tar.bz2";
            inherit sha256;
          };
        })
    else
      lib.warn "php overlay: pinned nixpkgs ${name} is already ${orig.version} (>= ${version}); drop this target" orig;

  php =
    name:
    if !(pinned ? ${name}) then
      throw "php overlay: ${name} does not exist in the pinned nixpkgs ${pin.rev}"
    else if targets ? ${name} then
      bump name targets.${name}
    else
      pinned.${name};

  # Node.js works the same way: nodejs_XX (what Nixpacks installs), its
  # nodejs-slim_XX build and corepack_XX come from the pin, so every app gets
  # the same Node derivations and downloads them from a cache. Lines without a
  # target are the pin's own build, served by cache.nixos.org.
  nodeMajors = [
    "22"
    "24"
  ];

  # Security bumps ahead of the pin.
  # 2026-12-09 security release; nixpkgs has 24.24.0 only in staging.
  nodeTargets = {
    "24" = {
      version = "24.24.0";
      sha256 = "8ee4652b61182ed3770d20d2d2e3ac9cdab571328ebd3f0289359ae2392fbbdd";
      # Added to the pin's CI_SKIP_TESTS. test-blocklist (line 891) expects
      # the bundled libuv 1.52.1, whose uv_ip6_addr truncates a zoned address
      # to 39 chars. The pin links the shared libuv 1.53.0 (libuv#5135 sized
      # that buffer to INET6_ADDRSTRLEN), so a 45-char mixed-notation address
      # still matches the BlockList and the assertion sees true.
      skipTests = [ "test-blocklist" ];
    };
  };

  nodeDir = pinned.path + "/pkgs/development/web/nodejs";

  # Re-evaluates the pin's own vXX.nix and swaps only the version and hash it
  # passes to buildNodejs. nodejs.nix derives build flags (shared libraries,
  # bundled corepack) from the version it is called with, so overrideAttrs on
  # the finished package would keep the old version's flags. skipTests only
  # appends to the test list, which is safe to change afterwards.
  bumpNode =
    major:
    {
      version,
      sha256,
      skipTests ? [ ],
    }:
    let
      orig = pinned."nodejs-slim_${major}";
      skip =
        pkg:
        if skipTests == [ ] then
          pkg
        else
          pkg.overrideAttrs (old: {
            checkFlags = map (
              f: if lib.hasPrefix "CI_SKIP_TESTS=" f then f + "," + lib.concatStringsSep "," skipTests else f
            ) old.checkFlags;
          });
    in
    if lib.versionOlder orig.version version then
      skip (
        pinned.callPackage (nodeDir + "/v${major}.nix") {
          callPackage =
            fn: args:
            let
              built = pinned.callPackage fn args;
            in
            if baseNameOf (toString fn) == "nodejs.nix" then
              buildArgs: built (buildArgs // { inherit version sha256; })
            else
              built;
        }
      )
    else
      lib.warn "php overlay: pinned nixpkgs nodejs-slim_${major} is already ${orig.version} (>= ${version}); drop this target" orig;

  nodeAttrs =
    major:
    let
      slim =
        if nodeTargets ? ${major} then bumpNode major nodeTargets.${major} else pinned."nodejs-slim_${major}";
    in
    {
      "nodejs-slim_${major}" = slim;
      "nodejs_${major}" = pinned.callPackage (nodeDir + "/symlink.nix") { nodejs-slim = slim; };
      "corepack_${major}" = pinned.callPackage (nodeDir + "/corepack.nix") { nodejs = slim; };
    };
in
# A target for a branch that is not listed would silently do nothing.
assert lib.assertMsg (lib.all (t: lib.elem t branches) (lib.attrNames targets))
  "php overlay: every target must be one of ${toString branches}";
assert lib.assertMsg (lib.all (t: lib.elem t nodeMajors) (lib.attrNames nodeTargets))
  "php overlay: every node target must be one of ${toString nodeMajors}";
lib.genAttrs branches php // lib.mergeAttrsList (map nodeAttrs nodeMajors)
