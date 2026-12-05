{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "yaml-schema-router";
  version = "unstable-2026-12-03";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    # WARN: Using fork while waiting for https://github.com/tepea-code/yaml-schema-router/pull/4
    owner = "mikaelelkiaer";
    repo = "yaml-schema-router";
    rev = "66ffac22c5f5b7ca29b03573254a7a9913eac3bb"; # main
    sha256 = "04iklcy8791gcyd05ydkrb2d7r89yfa6pyjbnbvvrliihxw00vzr";
  };

  vendorHash = null;

  ldflags = [ "-s" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Content-based JSON schema routing for YAML LSP (Neovim/Helix/Emacs";
    homepage = "https://github.com/traiproject/yaml-schema-router";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ ];
    mainProgram = "yaml-schema-router";
  };
})
