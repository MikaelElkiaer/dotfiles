# Automatic GC + store dedup; option names are identical on NixOS and nix-darwin
{
  nix.gc.automatic = true;
  nix.gc.options = "--delete-older-than 14d";
  nix.optimise.automatic = true;
}
