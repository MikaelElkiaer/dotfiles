# Binary cache filled by .github/workflows/nix-build.yml
# - inert until `name` and `publicKey` are set (from the cache's page on cachix.org)
{ lib, ... }:
let
  name = "mikaelelkiaer";
  publicKey = "mikaelelkiaer.cachix.org-1:vPLZsPM/Q+mdCfpQH8fVNuFnVUJjgZIrb4yFMTR1JHw=";
in
{
  nix.settings = lib.mkIf (publicKey != "") {
    extra-substituters = [ "https://${name}.cachix.org" ];
    extra-trusted-public-keys = [ publicKey ];
  };
}
