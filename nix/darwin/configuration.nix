{
  ...
}:
{
  documentation.enable = true;

  environment.shells = [ "/Users/mae/.nix-profile/bin/bash" ];

  # List packages installed in system profile. To search by name, run:
  # $ nix-env -qaP | grep wget
  environment.systemPackages = [
    # WARN: Desktop applications installed this way will not appear in Spotlight
    # - see https://github.com/nix-darwin/nix-darwin/issues/1576
    # - use `homebrew.casks` instead
  ];

  # Manage Homebrew packages
  # - Homebrew itself is installed by nix-homebrew, see flake.nix
  homebrew = {
    enable = true;
    brews = [
      "lastpass-cli"
      "pint"
      "tinyproxy"
      "tree-sitter-cli"
    ];
    casks = [
      "1password-cli"
      "alfred@5"
      "bettershot"
      "caffeine"
      "chainguard-dev/tap/chainctl"
      "font-noto-nerd-font"
      "font-noto-sans-mono"
      "kitty"
      "podman-desktop"
    ];
    extraConfig = ''
      # INFO: Manage some homebrew outside nix-darwin, e.g.:
      # ```ruby
      # tap some-owner/some-repo, trusted: true
      # brew some-owner/some-repo/some-brew, trusted: true
      # ```
      local_brewfile = File.expand_path("~/.Brewfile.local")
      instance_eval(File.read(local_brewfile)) if File.exist?(local_brewfile)
    '';
    # Delete undeclared brews and casks
    onActivation.cleanup = "zap";
    taps = [
      {
        name = "chainguard-dev/tap";
        trusted = true;
      }
    ];
  };

  # Necessary for using flakes on this system.
  nix.settings.experimental-features = "nix-command flakes";

  # Enable finger print for sudo
  security.pam.services.sudo_local = {
    enable = true;
    reattach = true;
    touchIdAuth = true;
  };

  services.aerospace = {
    enable = true;
    settings = builtins.fromTOML (builtins.readFile ./aerospace.toml);
  };

  # Borders around the focused window, in gruvbox purple
  services.jankyborders = {
    enable = true;
    active_color = "0xffd3869b";
    inactive_color = "0x00000000";
    hidpi = true;
  };

  system.defaults.dock.autohide = true;
  # Keep Spaces in a fixed order, recommended by AeroSpace
  system.defaults.dock.mru-spaces = false;
  system.defaults.NSGlobalDomain._HIHideMenuBar = true;
  # Disable "Displays have separate Spaces", recommended by AeroSpace
  system.defaults.spaces.spans-displays = true;

  system.primaryUser = "mae";

  # Used for backwards compatibility, please read the changelog before changing.
  # $ darwin-rebuild changelog
  system.stateVersion = 6;
  system.tools.darwin-uninstaller.enable = false;
}
