# FIXME: 2026-11-12 gh-stack 0.3.0 added a scripts/test main package
# which gets installed as bin/test and collides with coreutils' test,
# drop once nixpkgs sets subPackages
final: prev: {
  gh-stack = prev.gh-stack.overrideAttrs {
    subPackages = [ "." ];
  };
}
