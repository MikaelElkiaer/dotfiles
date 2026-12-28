---
name: nix-overlay-cleanup
description: Check the temporary overlays in overlays/ of this dotfiles repo and remove the ones that are no longer needed, or refresh their FIXME headers. Use when the user asks whether overlays or workarounds are still needed, wants to clean up or drop overlays or FIXMEs, mentions that a nixpkgs fix landed, or after an update PR has been merged, even when they only say "check the overlays" or "any FIXMEs we can drop?".
---

# Check and drop obsolete overlays

Every file in `overlays/` is a temporary workaround for a broken nixpkgs package.
Each one starts with a FIXME header that says what broke, which version broke, and
when to drop it (see the nix-overlay-fix skill). Overlays that outlive their purpose
cost rebuilds and hide upstream changes. So check them now and then, and remove the
ones nixpkgs no longer needs.

This is judgement, not a checklist. Gather evidence for each overlay, cheapest
first, and stop once the answer is clear. The last word is always "does it build
without the overlay?", and CI on the resulting PR settles that.

## 1. Start from main

```bash
git fetch origin
git switch -c drop-overlays origin/main
```

`flake.lock` on main decides which nixpkgs is checked. An overlay can only go once
the fix is in that locked revision, not merely in nixpkgs master.

## 2. Read every overlay

For each `overlays/*.nix`, note the package, the broken version, the drop condition,
the linked issues and PRs, and which attribute the overlay changes (`postPatch`,
`disabledTests`, `buildGoModule`, …).

## 3. Gather evidence

Use whichever checks fit the overlay. You rarely need all of them.

- **Linked nixpkgs PRs and issues.** `gh pr view <n> -R NixOS/nixpkgs --json state,mergedAt,baseRefName,mergeCommit`.
  A merged PR only counts once the locked nixpkgs contains it:

  ```bash
  rev=$(jq -r '.nodes[.nodes.root.inputs.nixpkgs].locked.rev' flake.lock)
  gh api "repos/NixOS/nixpkgs/compare/<merge-sha>...$rev" -q .status   # ahead/identical = contained
  ```

  A PR merged into `release-*` or `staging` is not in unstable yet ("diverged").
  A closed issue means little until the fix commit is in the lock. If a PR was
  closed without merging, look for its replacement.
- **The package moved on.** Compare the locked version with the one in the header.
  Use `nixpkgs` without the overlays:

  ```bash
  nix eval --impure --raw --expr '(builtins.getFlake (toString ./.)).inputs.nixpkgs.legacyPackages.aarch64-darwin.<pkg>.version'
  ```

  The same expression can show whether nixpkgs already does what the overlay does
  (`.subPackages`, `.disabledTests`, `.postPatch`, …). Python packages are under `python3Packages.<name>`.
- **The overlay has no effect any more.** If no host's closure contains the
  package, the overlay changes nothing. Delete the file, compare the `drvPath` of every
  host target with and without it, and restore it with `git checkout -- overlays/<file>`:

  ```bash
  nix eval --raw '.#darwinConfigurations."<host>".system.drvPath'
  nix eval --raw '.#nixosConfigurations."<host>".config.system.build.toplevel.drvPath'
  nix eval --raw '.#homeConfigurations."<user>@<host>".activationPackage.drvPath'
  ```

  The names are in `nix flake show`. Identical paths everywhere mean the overlay is dead code.
- **The overlay no longer applies.** A `--replace-fail` that stops matching fails
  the build. That usually means upstream changed the code, often with the fix.
- **Build without it.** When the evidence says "probably fixed", delete the file
  and build the package on a system that failed:

  ```bash
  nom build --no-link '.#darwinConfigurations."<host>".pkgs.<pkg>'
  ```

  If it builds, the overlay is obsolete. If this machine can't build that system,
  leave the check to CI on the PR.

## 4. Decide

| Verdict | Action |
|---|---|
| Obsolete: fix in the lock, builds without it, or no effect | Delete the overlay |
| Still needed, header still right | Leave it |
| Still needed, header out of date (PR closed, new PR, new version broke) | Refresh the FIXME header: new links, a drop condition you can actually check, keep the original date |
| Unclear, can't verify here | Leave it, and tell the user what would settle it |

When an overlay only exists because of a package the user may no longer want,
say so as a fact ("only code-review-graph pulls in anthropic"). Dropping that
package is the user's call. Don't guess at their plans.

## 5. Commit

Make one commit per overlay on `drop-overlays`, so a wrong call can be reverted on its own:

```
overlays/<pkg>: Drop, <why>          e.g. overlays/gfxstream: Drop, nixpkgs#607718 is in unstable
overlays/<pkg>: Update FIXME, <what> e.g. overlays/python-fastmcp: Update FIXME, track nixpkgs#608100
```

If nothing changed, delete the branch and just report.

If time allows, run `just build` on the branch. It confirms this host builds
without the dropped overlays.

## 6. Open the PR

Pushing is visible to others, so ask the user first. Then:

```bash
git push -u origin drop-overlays
gh pr create --base main --title "overlays: Drop obsolete overlays" --body "<the report below>"
```

The PR's Nix Build run is the real check across all systems. If it fails for one
overlay, revert that commit on the branch and push again. That overlay is still needed.

## Report

End with one row per overlay:

| Overlay | Verdict | Evidence | Action |
|---|---|---|---|
| gfxstream | obsolete | nixpkgs#607718 merged, in the lock (ahead) | dropped |
| python-fastmcp | still needed | nixpkgs#607352 open, test still in nixpkgs `disabledTests`? no | kept |

Then say what wasn't verified (systems not built locally, runtime) and what the
user needs to do (approve the push, merge once green).
