# Binary cache filled by .github/workflows/nix-build.yml
# - inert until `name` and `publicKey` are set (from the cache's page on cachix.org)
{ lib, ... }:
let
  name = "";
  publicKey = "";
in
{
  nix.settings = lib.mkIf (publicKey != "") {
    extra-substituters = [ "https://${name}.cachix.org" ];
    extra-trusted-public-keys = [ publicKey ];
  };
}
