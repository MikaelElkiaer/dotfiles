# FIXME: 2026-12-29 aerospace 0.21.3 lacks `layout --for-next-detected-window`
# (added in 0.22.0, used by the kubelogin wrappers in nix/home/hosts),
# drop once nixpkgs merges #601806
#
# https://github.com/NixOS/nixpkgs/pull/601806
final: prev: {
  aerospace = prev.aerospace.overrideAttrs (finalAttrs: _: {
    version = "0.23.0-Beta";
    src = prev.fetchzip {
      url = "https://github.com/nikitabobko/AeroSpace/releases/download/v${finalAttrs.version}/AeroSpace-v${finalAttrs.version}.zip";
      hash = "sha256-4qrUipy0/Macwv6Pz3ByNPpT2m/kpl2kCj+QzeBvA44=";
    };
  });
}
