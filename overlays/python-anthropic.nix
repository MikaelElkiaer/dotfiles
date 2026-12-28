# FIXME: 2026-12-28 python3Packages.anthropic 2.10.0 fails on darwin:
# test_aiohttp_refused_connection_is_not_a_timeout times out in the sandbox
# instead of getting ECONNREFUSED, drop once nixos-unstable contains
# nixpkgs#607860 (merged to master 2026-12-27)
#
# https://github.com/NixOS/nixpkgs/pull/607860
final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyfinal: pyprev: {
      anthropic = pyprev.anthropic.overridePythonAttrs (
        old:
        prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
          disabledTests = (old.disabledTests or [ ]) ++ [
            "test_aiohttp_refused_connection_is_not_a_timeout"
          ];
          __darwinAllowLocalNetworking = true;
        }
      );
    })
  ];
}
