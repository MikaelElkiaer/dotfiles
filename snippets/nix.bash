cmd() {
  # Collect garbage
  nix-collect-garbage --delete-old

  # Search packages
  nix search nixpkgs --offline

  # Search packages by binary
  , --print-packages

  # Update package cache
  nix-channel --update

  # Open home-manager manpage
  man home-configuration.nix

  # Generate package from URL
  nix-init -u "$(arg:url)" "./pkgs/$(arg:name).nix"

  # Build local package
  nix build --impure --expr "(import <nixpkgs> {}).callPackage ./pkgs/$(arg:name).nix {}" -L
}
