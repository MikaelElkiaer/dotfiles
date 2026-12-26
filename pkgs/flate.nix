{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "flate";
  version = "0.8.3";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "home-operations";
    repo = "flate";
    tag = "v${finalAttrs.version}";
    hash = "sha256-IaeXweecguO3JPJoZOLTgsr1TBrGIpYbC0CieRLxero=";
  };

  vendorHash = "sha256-sh9RIFVyJ/mPm73pOPdxFEReM4ZEO3kXaE3+dqn0ZxA=";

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
