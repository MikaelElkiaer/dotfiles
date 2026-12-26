set shell := ["bash", "-c"]

system_os := `uname`
hostname := `hostname -s`
user := `whoami`
is_nixos := `if [ -f /etc/NIXOS ]; then echo "true"; else echo "false"; fi`

flake_target := if system_os == "Darwin" {
    ".#" + hostname
} else {
    if is_nixos == "true" {
        ".#" + hostname
    } else {
        ".#" + user + "@" + hostname
    }
}

switch_cmd := if system_os == "Darwin" {
    "sudo darwin-rebuild switch --flake " + flake_target
} else {
    if is_nixos == "true" {
        "sudo nixos-rebuild switch --flake " + flake_target
    } else {
        "home-manager switch --flake " + flake_target
    }
}

# Show help (default)
default:
    @just --list

# Log in to GitHub CLI
login-gh:
    gh auth login --hostname=github.com --git-protocol=https --scopes=notifications,read:packages,read:org,read:project

# Commit changes with diff - based on evaluation of pending changes
commit-diff:
    #!/usr/bin/env bash
    set -Eeuo pipefail

    export NIX_CONFIG="access-tokens = github.com=$(gh auth token)"

    git add -u .
    if git diff --cached --exit-code &>/dev/null; then
        echo "[INF] No changes to commit"
        exit 0
    fi

    diff="$(nix-diff-summary HEAD)"

    # scissors: keep the diff's `#` headers, strip only git's own comments below the scissors line
    git commit --cleanup=scissors --template=<(echo ""; echo; echo "$diff")

# Pull private files listed in ~/.dotfiles from the password manager
secrets-pull:
    ./home/nixos/bin/dotfiles-secrets pull

# Push private files listed in ~/.dotfiles to the password manager
secrets-push:
    ./home/nixos/bin/dotfiles-secrets push

# Apply configuration
switch:
    @echo "[INF] Switching to new configuration for {{flake_target}}..."
    {{switch_cmd}}

# Build without applying, like CI: the current host, or a package (system defaults to the current one)
build package="" system="":
    #!/usr/bin/env bash
    set -Eeuo pipefail

    if [ -n "{{package}}" ]; then
        system="{{system}}"
        [ -n "$system" ] || system="$(nix eval --impure --raw --expr builtins.currentSystem)"
        target=".#packages.$system.{{package}}"
    elif [ -n "{{system}}" ]; then
        echo "[ERR] A system needs a package: just build <package> {{system}}" >&2
        exit 1
    elif [ "{{system_os}}" = "Darwin" ]; then
        target='.#darwinConfigurations."{{hostname}}".system'
    elif [ "{{is_nixos}}" = "true" ]; then
        target='.#nixosConfigurations."{{hostname}}".config.system.build.toplevel'
    else
        target='.#homeConfigurations."{{user}}@{{hostname}}".activationPackage'
    fi

    echo "[INF] Building $target..."
    nom build --keep-going --no-link "$target"

# Update root flake, then diff/commit (CI's nix-build run is the build check)
update:
    #!/usr/bin/env bash
    set -Eeuo pipefail
    trap 'rm -f ./diff' EXIT

    export NIX_CONFIG="${NIX_CONFIG:-access-tokens = github.com=$(gh auth token 2>/dev/null || echo '')}"
    
    echo "[INF] Updating root flake..."
    nix flake update
    
    nix-diff-summary > ./diff
    
    if ! [ -s ./diff ]; then
        echo "[INF] No updates found"
        exit 0
    fi
    
    echo "[INF] Updates found:"
    cat ./diff
    
    {{just_executable()}} _commit-or-amend "chore(deps): Update Nix dependencies" flake.lock

# Update a custom package, then diff/commit (CI's nix-build run is the build check)
update-package package:
    #!/usr/bin/env bash
    set -Eeuo pipefail
    trap 'rm -f ./diff' EXIT

    export NIX_CONFIG="${NIX_CONFIG:-access-tokens = github.com=$(gh auth token 2>/dev/null || echo '')}"
    
    echo "[INF] Updating custom package {{package}}..."
    ./home/nixos/bin/nix-package-update . {{package}}
    
    if git diff --quiet -- pkgs/ flake.nix; then
        echo "[INF] No updates found for {{package}}"
        exit 0
    fi

    nix-diff-summary > ./diff 2>/dev/null || git diff > ./diff
    
    if ! [ -s ./diff ]; then
        echo "[INF] No updates found"
        exit 0
    fi
    
    echo "[INF] Updates found:"
    cat ./diff
    
    {{just_executable()}} _commit-or-amend "chore(deps): Update {{package}}" pkgs/ flake.nix

# Update all custom packages
update-packages:
    #!/usr/bin/env bash
    set -Eeuo pipefail
    for pkg in $(./home/nixos/bin/nix-package-update . --list | jq -r '.[]'); do
        echo "[INF] Updating $pkg..."
        just update-package "$pkg" || echo "[WARN] Failed to update $pkg" >&2
    done

# Stage paths and commit with ./diff as body, amending an unpushed commit with the same subject
[private]
_commit-or-amend msg +paths:
    #!/usr/bin/env bash
    set -Eeuo pipefail

    git add {{paths}}

    if git diff --cached --exit-code &>/dev/null; then
        echo "[INF] No changes to commit"
        exit 0
    fi

    LATEST_MSG="$(git show --format=format:%s --quiet)"
    if [ "$LATEST_MSG" = "{{msg}}" ] && ! git log --exit-code origin/main..main &>/dev/null; then
        echo "[INF] Amending unpushed update commit..."
        git commit --amend --file=<(echo "{{msg}}"; echo; cat ./diff)
    else
        echo "[INF] Creating new update commit..."
        git commit --file=<(echo "{{msg}}"; echo; cat ./diff)
    fi
