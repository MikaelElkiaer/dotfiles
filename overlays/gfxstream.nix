# FIXME: 2026-12-28 gfxstream 0.1.2 fails on darwin with clang 23: MacNative.m
# declares IOSurfaceRef* (already a pointer type) -> incompatible pointer types,
# drop once nixpkgs merges #607718 (closes #607201)
#
# https://github.com/NixOS/nixpkgs/issues/607201
# https://github.com/NixOS/nixpkgs/pull/607718
final: prev: {
  gfxstream = prev.gfxstream.overrideAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + prev.lib.optionalString prev.stdenv.hostPlatform.isDarwin ''
        substituteInPlace host/gl/glestranslator/EGL/MacNative.m \
          --replace-fail 'IOSurfaceRef* surface = (IOSurfaceRef*)iosurface;' 'IOSurfaceRef surface = (IOSurfaceRef)iosurface;'
      '';
  });
}
