set shell := ["bash", "-c"]

system_os := `uname`
is_ci := env("GITHUB_ACTIONS", "false")
hostname := if is_ci == "true" { "github-runner" } else { `hostname -s` }
user := if is_ci == "true" { "runner" } else { `whoami` }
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

build_cmd := if system_os == "Darwin" {
    "darwin-rebuild build --flake " + flake_target
} else {
    if is_nixos == "true" {
        "nixos-rebuild build --flake " + flake_target
    } else {
        "home-manager build --flake " + flake_target
    }
}

# Show help (default)
default:
    @just --list

# Log in to GitHub CLI
login-gh:
    gh auth login --hostname=github.com --git-protocol=https --scopes=notifications,read:packages,read:org,read:project

# Build configuration and commit changes with diff
build:
    #!/usr/bin/env bash
    set -Eeuo pipefail

    export NIX_CONFIG="access-tokens = github.com=$(gh auth token)"

    git add -u .
    if git diff --cached --exit-code &>/dev/null; then
        echo "[INF] No changes to commit"
        exit 0
    fi

    diff="$(nix-diff-summary HEAD)"

    git commit --template=<(echo "feat(nix): Update configuration"; echo; echo "$diff")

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

# Update root flake, then build/diff/commit
update:
    #!/usr/bin/env bash
    set -Eeuo pipefail
    trap 'rm -f ./result ./diff' EXIT

    export NIX_CONFIG="${NIX_CONFIG:-access-tokens = github.com=$(gh auth token 2>/dev/null || echo '')}"
    
    echo "[INF] Updating root flake..."
    nix flake update
    
    echo "[INF] Building and checking for changes..."
    {{build_cmd}}
    
    nix-diff-summary > ./diff
    
    if ! [ -s ./diff ]; then
        echo "[INF] No updates found"
        exit 0
    fi
    
    echo "[INF] Updates found:"
    cat ./diff
    
    git add flake.lock
    
    if git diff --cached --exit-code &>/dev/null; then
        echo "[INF] No changes to commit"
        exit 0
    fi
    
    LATEST_MSG="$(git show --format=format:%s --quiet)"
    if [ "$LATEST_MSG" = "chore(deps): Update Nix dependencies" ] && ! git log --exit-code origin/main..main &>/dev/null; then
        echo "[INF] Amending unpushed update commit..."
        git commit --amend --file=<(echo "chore(deps): Update Nix dependencies"; echo; cat ./diff)
    else
        echo "[INF] Creating new update commit..."
        git commit --file=<(echo "chore(deps): Update Nix dependencies"; echo; cat ./diff)
    fi

# Update a custom package, then build/diff/commit
update-package package:
    #!/usr/bin/env bash
    set -Eeuo pipefail
    trap 'rm -f ./result ./diff' EXIT

    export NIX_CONFIG="${NIX_CONFIG:-access-tokens = github.com=$(gh auth token 2>/dev/null || echo '')}"
    
    echo "[INF] Updating custom package {{package}}..."
    ./home/nixos/bin/nix-package-update . {{package}}
    
    if git diff --quiet -- home/nixos/.config/home-manager/packages/ flake.nix; then
        echo "[INF] No updates found for {{package}}"
        exit 0
    fi

    # The host config may not include this package (e.g. in CI), build it directly
    echo "[INF] Building {{package}}..."
    nix build --no-link ".#{{package}}"

    echo "[INF] Building and checking for changes..."
    {{build_cmd}}
    
    nix-diff-summary > ./diff 2>/dev/null || git diff > ./diff
    
    if ! [ -s ./diff ]; then
        echo "[INF] No updates found"
        exit 0
    fi
    
    echo "[INF] Updates found:"
    cat ./diff
    
    git add home/nixos/.config/home-manager/packages/ flake.nix
    
    if git diff --cached --exit-code &>/dev/null; then
        echo "[INF] No changes to commit"
        exit 0
    fi
    
    LATEST_MSG="$(git show --format=format:%s --quiet)"
    if [ "$LATEST_MSG" = "chore(deps): Update {{package}}" ] && ! git log --exit-code origin/main..main &>/dev/null; then
        echo "[INF] Amending unpushed update commit..."
        git commit --amend --file=<(echo "chore(deps): Update {{package}}"; echo; cat ./diff)
    else
        echo "[INF] Creating new update commit..."
        git commit --file=<(echo "chore(deps): Update {{package}}"; echo; cat ./diff)
    fi

# Update all custom packages
update-packages:
    #!/usr/bin/env bash
    set -Eeuo pipefail
    for pkg in $(./home/nixos/bin/nix-package-update . --list | jq -r '.[]'); do
        echo "[INF] Updating $pkg..."
        just update-package "$pkg" || echo "[WARN] Failed to update $pkg" >&2
    done

# Compatibility/Legacy targets
alias darwin-switch := switch
alias hm-switch := switch
alias hm-update := update
alias hm-build := build
alias nix-switch := switch
alias nix-update := update



