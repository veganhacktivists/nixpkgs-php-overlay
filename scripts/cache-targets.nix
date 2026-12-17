# What scripts/push-cache.sh builds and uploads: per branch, exactly what the
# Nixpacks PHP provider installs (PHP with its default extensions) plus
# Composer. Apps that add extensions in composer.json (ext-*) need those added
# here too, or their deploy compiles them.
{
  nixpkgs,
  branches,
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
