{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:

buildGo127Module (finalAttrs: {
  pname = "diffyml";
  version = "1.8.4";

  src = fetchFromGitHub {
    owner = "szhekpisov";
    repo = "diffyml";
    tag = "v${finalAttrs.version}";
    hash = "sha256-nBFL6pdlpdY7Qe4CDi6acv9+KMLhlCyOVZTlPQhW/Z4=";
  };

  vendorHash = "sha256-i9/7BGDMvMIbVBaYM4cMUtLzK7m7ZEdsYuvOKlLzSAo=";

  ldflags = [
    # WARN: Might cause issues with anti-virus
    # "-s"
    "-w"
    "-X=main.version=${finalAttrs.version}"
    "-X=main.commit=${finalAttrs.src.rev}"
  ];

  meta = {
    description = "A fast, structural YAML diff tool — in a single-dependency binary";
    homepage = "https://github.com/szhekpisov/diffyml";
    changelog = "https://github.com/szhekpisov/diffyml/blob/${finalAttrs.src.rev}/CHANGELOG.md";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ ];
    mainProgram = "diffyml";
  };

  # WARN: Build only main package, since others are currently failing tests
  subPackages = [ "." ];
})
