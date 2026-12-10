{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "flate";
  version = "0.8.2";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "home-operations";
    repo = "flate";
    tag = "v${finalAttrs.version}";
    hash = "sha256-hK5+M01KYTaAkgpL4JzJtnJl93Wksxv071V307OqiI4=";
  };

  vendorHash = "sha256-D9YXzrOkcdam4qG6uiYOoPMGHj1ZD08ST49OiguObkU=";

  ldflags = [
    "-s"
    "-w"
    "-X=main.version=${finalAttrs.version}"
  ];

  # Several upstream tests fail in the darwin Nix sandbox; upstream CI runs them.
  doCheck = false;

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Inflate, validate, and diff Flux resources";
    homepage = "https://github.com/home-operations/flate";
    changelog = "https://github.com/home-operations/flate/blob/${finalAttrs.src.rev}/CHANGELOG.md";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ ];
    mainProgram = "flate";
  };
})
