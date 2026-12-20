# What scripts/push-cache.sh builds and uploads: per branch, exactly what the
# Nixpacks PHP provider installs (PHP with its default extensions) plus
# Composer. Apps that add extensions in composer.json (ext-*) need those added
# here too, or their deploy compiles them. Plus the overlay's Node.js per major
# (nodejs_XX as Nixpacks installs it, and corepack_XX).
{
  nixpkgs,
  branches,
  nodeMajors ? [
    "22"
    "24"
  ],
}:
let
  pkgs = import nixpkgs {
    overlays = [ (import ../default.nix) ];
    config = { };
  };
in
builtins.concatMap (b: [
  (pkgs.${b}.withExtensions (pe: pe.enabled ++ [ ]))
  pkgs."${b}Packages".composer
]) branches
++ builtins.concatMap (m: [
  pkgs."nodejs_${m}"
  pkgs."corepack_${m}"
]) nodeMajors
