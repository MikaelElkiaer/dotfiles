{
  config,
  homeDirectory,
  lib,
  pkgs,
  username,
  ...
}:

{
  imports = [
    ./modules/neovim.nix
  ];

  home.username = lib.mkForce username;
  home.homeDirectory = lib.mkForce homeDirectory;

  # This value determines the Home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new Home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update Home Manager without changing this value. See
  # the Home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "24.05";

  home.packages = with pkgs; [
    bash-preexec
    bat
    cargo
    cloud-provider-kind
    comma
    dagger
    delta
    devbox
    diffyml
    docker-credential-helpers
    fd
    file
    flate # Local FluxCD rendering
    fluxcd
    fzf
    gh
    gh-dash
    gh-enhance
    gh-markdown-preview
    gh-stack
    git
    glow
    gnused
    go
    golangci-lint
    gitmux
    gnumake
    just
    kind
    kustomize
    k9s
    krew
    kubectl
    kubectl-validate
    (wrapHelm kubernetes-helm {
      plugins = [
        kubernetes-helmPlugins.helm-diff
        kubernetes-helmPlugins.helm-schema
      ];
    })
    lazygit
    ncurses
    nix-init
    nix-output-monitor
    nix-prefetch-git
    nodejs
    podman
    python3
    recall
    ripgrep
    skopeo
    sofka
    tlrc # tldr (Rust)
    tmux
    tree
    trivy
    unzip
    update-nix-fetchgit
    util-linux # common unix utilities
    uutils-coreutils-noprefix
    uv
    viddy
    yaml-schema-router
    wget
    xclip
    xsel
    xdg-utils
    yank
    yq-go
    zoxide
  ];

  home.file =
    let
      dotfilesHome = "${config.home.homeDirectory}/Repositories/GitHub/dotfiles/home/nixos";
      link = path: { source = config.lib.file.mkOutOfStoreSymlink "${dotfilesHome}/${path}"; };
      # Directories linked as a whole, target = source path
      dirs = [
        ".config/gh-dash"
        ".config/kitty"
        ".config/k9s"
        ".config/lazygit"
        ".config/nvimpager"
        ".config/tmux"
        ".config/velvet"
        ".config/yamllint"
        "bin"
      ];
      # Single files, target = source path
      files = [
        ".bash_aliases"
        ".claude/settings.json"
        # TODO: Turn into a module? Dynamically set 'credsStore' based on OS or other config
        ".config/containers/auth.json"
        ".gitconfig"
        ".inputrc"
        ".local/share/bash-completion/completions/ic-picker"
        ".local/share/bash-completion/completions/k"
      ];
    in
    lib.genAttrs dirs (p: link p // { recursive = true; })
    // lib.genAttrs files link
    // {
      # Target differs from source
      ".bashrc_extra" = link ".bashrc";
      ".config/recall/snippets" = link "../../snippets";
      ".docker/config.json" = link ".config/containers/auth.json";
    };

  launchd.agents = {
    gh-notifications-counter = {
      config = {
        EnvironmentVariables = {
          PATH = "${
            lib.makeBinPath [
              pkgs.bash
              pkgs.gh
              pkgs.uutils-coreutils-noprefix
            ]
          }:/usr/local/bin:/usr/bin";
        };
        Program = "${config.home.homeDirectory}/bin/gh-notifications-counter";
        RunAtLoad = true;
        StartInterval = 60;
      };
      enable = true;
    };
  };

  nix = {
    package = lib.mkDefault pkgs.nixVersions.latest;

    gc = {
      automatic = true;
      options = "--delete-older-than 14d";
    };

    settings.experimental-features = [
      "flakes"
      "nix-command"
    ];
  };

  programs.home-manager.enable = true;

  programs.bash = {
    enable = true;
    # don't put duplicate lines or lines starting with space in the history
    historyControl = [ "ignoreboth" ];
    # Nix specifics first, so the portable ~/.bashrc_extra finds nix tools on PATH
    bashrcExtra = ''
      if [[ $- == *i* ]]; then
        # home.sessionVariables (non-login shells do not read ~/.profile themselves)
        if [ -f ~/.profile ]; then
          . ~/.profile
        fi

        # Nix and Home-Manager
        # - also when after /bin: macOS path_helper moves system dirs first in nested login shells (e.g. tmux)
        if [[ ":$PATH:" != *":$HOME/.nix-profile/bin:"* || ":$PATH:" == *":/bin:"*"$HOME/.nix-profile/bin:"* ]]; then
          export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:$PATH"
        fi
      fi

      . ~/.bashrc_extra
    '';
  };

  programs.direnv.enable = true;
  programs.direnv.enableBashIntegration = true;

  programs.nix-index.enable = true;

  systemd.user = {
    services = {
      gh-notifications-counter = {
        Install.WantedBy = [ "default.target" ];
        Service = {
          Environment = [
            "PATH=${
              lib.makeBinPath [
                pkgs.bash
                pkgs.gh
              ]
            }:/usr/local/bin:/usr/bin"
          ];
          ExecStart = "${config.home.homeDirectory}/bin/gh-notifications-counter";
        };
        Unit.Description = "Count GitHub notifications";
      };
    };
    timers = {
      gh-notifications-counter = {
        Install.WantedBy = [ "timers.target" ];
        Timer = {
          OnCalendar = "*-*-* *:*:00";
          Persistent = true;
        };
        Unit.Description = "Count GitHub notifications every minute";
      };
    };
  };
}
