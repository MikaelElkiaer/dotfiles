# FIXME: 2026-12-28 python3Packages.fastmcp 3.4.7 test_storage_data_structure
# snapshot no longer matches the stored client dict (test-only), drop once
# nixpkgs#607352 is closed
#
# https://github.com/NixOS/nixpkgs/issues/607352
final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyfinal: pyprev: {
      fastmcp = pyprev.fastmcp.overridePythonAttrs (old: {
        disabledTests = (old.disabledTests or [ ]) ++ [ "test_storage_data_structure" ];
      });
    })
  ];
}
