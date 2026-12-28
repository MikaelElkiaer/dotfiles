---
name: nix-overlay-fix
description: Fix a failed Nix build in this dotfiles repo by adding a temporary overlay in overlays/. Use whenever a build fails, whether in the "Nix Build" GitHub workflow on a PR from "Nix Flake Update" or "Nix Custom Packages Update", or in `just build` locally, and also when the user names a broken nixpkgs package, pastes a nixpkgs issue or Hydra link, or asks to work around, patch, pin or override a package that no longer builds. Use it even when the user only says "fix the failing PR build", "the build is red", "the update PR fails", or pastes a link to a failed workflow run.
---

# Fix a failed build with an overlay

The fleet tracks nixpkgs unstable. When an update breaks a package, the fix is a
small, temporary overlay that unblocks the build until nixpkgs or upstream fixes
it properly. The overlay has to be easy to find and easy to delete later: the nix-overlay-cleanup
skill removes overlays that are no longer needed, and it relies on the header
comment to know what to check.

The goal is a green build of the whole PR or host, not just the package the user
named. A request like "fix gfxstream" usually comes from a red update PR, and
fixing one of three failures still leaves it red. So fix the named package first,
then deal with every other failure the same way. Fix it, or, when the fix is the
user's call (such as dropping a package), report it.

Work through these steps in order. Each step says when to stop or go back.

## 1. Find the failure

Start with the GitHub logs. They already hold the failing build, and a local
rebuild can take an hour.

```bash
gh pr list --state open --json number,title,headRefName   # find the update PR
gh pr checks <pr>                                        # which "Build <system>" job failed
gh run view <run-id> --log-failed                        # only the failed job's log
```

The build step runs with `--keep-going`, so the log lists every failing derivation.
For each failure, write down:

- the package name and version (from `error: builder for '/nix/store/…-<name>-<version>.drv' failed`)
- the system (from the job name: `Build aarch64-darwin`, …)
- the actual error lines: the compiler or test error, not the nix summary

Several failures are often one root cause (a library failing takes its dependents
with it). Fix the deepest one first.

The log can't show everything. A package whose dependency failed is never built,
so its own failure stays hidden until the dependency is fixed. Expect more failures
to appear after the first fix.

So, if this machine can build the failing system, start a full local build of the
PR branch in the background right after reading the log. Use `just build`, or
`just build <package> <system>` for a custom package in `pkgs/`. It takes the
longest of all the steps, and it runs while you research. It also reproduces the
error if the log was truncated.
A failure on a system this machine cannot build (for example x86_64-linux from a
Mac) can only be checked by CI. Say so instead of guessing.

## 2. Research the cause

Someone in nixpkgs has usually hit the failure already. Look before writing anything:

```bash
gh search issues --repo NixOS/nixpkgs "<pkg>" --state open --limit 10
gh search prs    --repo NixOS/nixpkgs "<pkg>" --limit 10
gh issue view <n> -R NixOS/nixpkgs --comments
```

- **Hydra**: `https://hydra.nixos.org/job/nixpkgs/trunk/<pkg>.<system>` shows when
  it started failing. The issue template usually links the exact build.
- **Fix already merged?** If a nixpkgs PR is merged and only waiting for
  nixos-unstable, check `https://nixpk.gs/pr-tracker.html?pr=<n>`. If it lands within
  a day or two, waiting may beat an overlay. Tell the user and let them decide.

## 3. Assess suggested fixes. Don't copy them.

Issues often include a workaround overlay. Treat it as a lead, not as the answer:

- What does it change: build flags, source code, the toolchain, or tests?
- Does it change runtime behaviour, or only make the build pass? Prefer the latter,
  and state it plainly when it does more.
- Is it the smallest change that works? `--replace-fail` in `substituteInPlace`
  is better than `--replace`, because it fails loudly once upstream changes the line.
- Did the commenter only test the build? Say so in your report.

## 4. Choose the fix

Pick the first option that works. Every option is temporary by design:

1. **A targeted workaround** for the actual error, usually the one from the issue:
   a `postPatch` substitution, a single patch from the upstream fix (`fetchpatch`), or a
   narrow compiler flag such as `-Wno-error=<flag>`.
2. **Pin the toolchain** that last worked: `override { buildGoModule = prev.buildGo126Module; }`,
   `stdenv = prev.llvmPackages_21.stdenv`, …
3. **Other `overrideAttrs` changes**: `doCheck = false`, disable one failing test,
   `subPackages`, drop a broken optional feature.
4. **Take the package from another nixpkgs**: `nixpkgs_master` (already a flake input,
   see `flake.nix`) when the fix is merged but not in unstable yet.
5. **Drop the package** that pulls the broken one into the closure. This is the
   last resort, and it is the user's call: ask first.

## 5. Write the overlay

One file per package: `overlays/<pkg>.nix`. `flake.nix` imports every file in
`overlays/` automatically, so the file needs no extra wiring. Match the existing files:

```nix
# FIXME: <YYYY-MM-DD> <pkg> <version> <what fails and why, one or two lines>,
# drop once <the concrete condition: nixpkgs merges #n / upstream releases x.y / …>
#
# <issue, PR or Hydra links>
final: prev: {
  <pkg> = prev.<pkg>.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace path/to/file.m \
        --replace-fail 'old text' 'new text'
    '';
  });
}
```

- The date is today, and the version is the one that fails.
- The drop condition is what the nix-overlay-cleanup skill checks, so make it testable:
  "drop once nixpkgs#607201 is closed", not "drop when fixed".
- Use `overrideAttrs { … }` without `old:` when nothing from the old attrs is needed.
- If only one platform fails, apply the change on that platform only, for example
  `prev.lib.optionalString prev.stdenv.hostPlatform.isDarwin ''…''` or
  `prev.lib.optionalAttrs …`. Any change to a derivation gives it a new hash. Then
  every other platform has to build the package from source instead of downloading
  it from the binary cache.

Run `git add overlays/<pkg>.nix` immediately. Flakes only see files tracked by git,
so an untracked overlay is silently ignored.

## 6. Verify locally

Build only the fixed package, through the host config so the overlay applies:

```bash
nom build --no-link '.#darwinConfigurations."<host>".pkgs.<pkg>'        # macOS
nom build --no-link '.#nixosConfigurations."<host>".pkgs.<pkg>'         # NixOS
nom build --no-link '.#homeConfigurations."<user>@<host>".pkgs.<pkg>'   # standalone home-manager
```

(`.#packages.<system>.<pkg>` only covers this repo's own packages, not nixpkgs ones.)
Then build the whole host again with `just build` (it uses `--keep-going`). Repeat
steps 2–6 for every failure that remains, including newly revealed ones, until it
is green. If the failing system can't be built here, say that CI will be the check.

If a fix doesn't work, go back to step 3 or 4 with the new error. Don't stack
workarounds in one overlay.

## 7. Commit

The fix goes straight onto the failing PR's branch (`nix-flake-update` or
`nix-update-<package>`), so the PR goes green and can be merged now. Check out that
branch before step 5 if you aren't on it. Make one commit per overlay, so each
can be reverted or dropped on its own. Use a condensed version of the FIXME header
as the message:

```
overlays/<pkg>: <what the fix does> until <drop condition>
```

For example: `overlays/gfxstream: Fix IOSurfaceRef pointer type for clang 23 until nixpkgs#607201`.

Then push to the PR branch, so the Nix Build workflow re-runs. That run is the
real check, especially for systems you couldn't build locally. Pushing is visible
to others, so confirm with the user first unless they already asked for a push.

While the PR is open, the update workflows add their nightly commits on top of the
branch (rebased onto `main`), so the overlay survives until the PR is squash-merged.

## Report

End with:

- every failure found (including ones the CI log hid), each marked fixed or left for the user
- the root cause, in one sentence each
- what each overlay changes, and whether that affects runtime
- how it was verified (local build / CI only), and anything not checked
- the drop condition

State facts, and don't guess at the user's plans. "Only code-review-graph pulls in
anthropic" is useful. "You plan to remove code-review-graph" is a guess drawn from a
commit subject. If something like that matters, ask.
