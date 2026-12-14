# Layout

- `flake.nix`: hosts and how they are built
- `nix/home/`: Home Manager config (`home.nix`), per-host extras (`hosts/<host>.nix`), modules
- `nix/darwin/`, `nix/nixos/`: system config for macOS and NixOS (WSL)
- `pkgs/`: custom packages, one file each, picked up automatically
- `overlays/`: overrides of nixpkgs (`FIXME`s with a date), one overlay per file, picked up automatically
- `home/nixos/`: plain dotfiles, symlinked into `~` by `nix/home/home.nix`
- `snippets/`, `tools/recall/`: shell snippets and the `recall` finder

# Bootstrapping

A new machine needs an entry in `hosts` in `flake.nix` (its `hostname -s`), and optionally `nix/home/hosts/<host>.nix`.
After the first switch, use `just switch` and `just update`.

## macOS and other Linux

### 1. [Install Nix](https://nixos.org/download/) with flakes enabled

```bash
sh <(curl -L https://nixos.org/nix/install) --daemon
mkdir -p ~/.config/nix
[ -f ~/.config/nix/nix.conf ] ||
  echo 'extra-experimental-features = flakes nix-command' > ~/.config/nix/nix.conf
```

### 2. Clone repo

The repo must live at `~/Repositories/GitHub/dotfiles`, `home.nix` links dotfiles from there.

```bash
mkdir -p ~/Repositories/GitHub
nix-shell -p git --run 'git clone https://github.com/MikaelElkiaer/dotfiles ~/Repositories/GitHub/dotfiles'
cd ~/Repositories/GitHub/dotfiles
```

### 3. First switch

```bash
# macOS (nix-darwin + Home Manager)
sudo nix run nix-darwin -- switch --flake ".#$(hostname -s)"
# Other Linux (standalone Home Manager)
nix run home-manager -- switch -b backup --flake ".#$(whoami)@$(hostname -s)"
```

## NixOS (WSL)

### 1. Install NixOS WSL distro

In PowerShell, download `nixos.wsl` from the [latest NixOS-WSL release](https://github.com/nix-community/NixOS-WSL/releases/latest), then:

```powershell
wsl --install --from-file nixos.wsl
wsl -d NixOS
```

### 2. Clone repo and switch

```bash
mkdir -p ~/Repositories/GitHub
nix-shell -p git --run 'git clone https://github.com/MikaelElkiaer/dotfiles ~/Repositories/GitHub/dotfiles'
cd ~/Repositories/GitHub/dotfiles
sudo nixos-rebuild switch --flake .#nixos
```

Extra CA certificates can go in `nix/nixos/certs/` (they must be `git add`ed for the flake to see them).

# Private files

Machine- or employer-specific files (extra `~/.bash_profile_*`, git `includeIf` targets, `~/.ssh/config`, ...) stay out of this repo.
They are listed in `~/.dotfiles` and synced with a password manager:

```bash
just secrets-push  # upload local files listed in ~/.dotfiles (creates or updates items)
just secrets-pull  # write vault items to their paths
```

Both commands list only files that differ, in `fzf` with a diff preview (all are selected by default).
A content hash per file is recorded at each sync (`$XDG_STATE_HOME/dotfiles-secrets/base`), so each file is shown as:

- `push`: changed locally since the last sync (or not in the vault yet)
- `pull`: changed in the vault since the last sync (or missing locally)
- `conflict`: changed on both sides, or never synced; asks before overwriting

Deletions are never synced.

`~/.dotfiles` holds `key=value` settings followed by one path per line, and is itself synced, so a fresh machine only needs `just secrets-pull`:

```ini
provider=op     # op (1Password) | none; default op
tag=dotfiles    # tag that marks synced items; default dotfiles
vault=Private   # optional, 1Password vault
~/.bash_profile_example
~/.example.gitconfig
~/.dotfiles
```

Each file is a Secure Note tagged with `tag`, with a text field `path` holding the target path and the file content in the notes.
Files are written with mode `0600`.

Without `~/.dotfiles`, `just secrets-pull` asks for provider and tag.

Hooks that pick up private files:

- `~/.bash_profile_*` is sourced by `.bashrc` (set environment variables here).
- `~/.override.gitconfig` and `~/.github.gitconfig` are included by `.gitconfig`.
- lazygit: export `LG_CONFIG_FILE="$XDG_CONFIG_HOME/lazygit/config.yml,$HOME/.lazygit-config.override.yaml"` from a private bash profile to add e.g. `services`.

# GitHub signing key

`.gitconfig` already includes an override file `~/.github.gitconfig` which applies to repositories withing directory `~/Repositories/GitHub`.

In order to set up SSH signing for GitHub, do the following:

1. Generate a new SSH key for signing:

```bash
ssh-keygen -t ed25519 -C "$(git config get user.email)" -f ~/.ssh/id_ed25519-github
```

2. Add the private key to the SSH agent:

```bash
eval "$(ssh-agent -s)"
# On macOS, when using Apple keychain:
ssh-add --apple-use-keychain ~/.ssh/id_ed25519-github
# Otherwise:
ssh-add ~/.ssh/id_ed25519-github
```

3. Copy the public key, in order to add it to a GitHub account as a "SSH signing key":

```bash
pbcopy < ~/.ssh/id_ed25519-github.pub
```

4. Add the allowed signers file:

```bash
echo "$(git config get user.email) $(cat ~/.ssh/id_ed25519-github.pub)" > ~/.ssh/allowed_signers
```

5. Add the following to `~/.github.gitconfig` (and list it in `~/.dotfiles`, see [Private files](#private-files)):

```ini
# vi:set ft=gitconfig:
[user]
  signingkey = ~/.ssh/id_ed25519-github.pub
[gpg]
  format = ssh
[commit]
  gpgsign = true
[gpg "ssh"]
  allowedSignersFile = ~/.ssh/allowed_signers
```

## Signoff

Not exactly related, but many projects will require signing off commits.
Be sure to commit using `git commit -s` (or `--signoff`).
When using `lazygit`, this is already enabled via `git.commit.signOff=true`.
