{
  lib,
  python3Packages,
  fetchFromGitHub,
  nix-update-script,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "termaid";
  version = "0.15.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "fasouto";
    repo = "termaid";
    tag = "v${finalAttrs.version}";
    hash = "sha256-k0bKM4QNX/8EGM0VpYfKaCWg8HrhHl935N2ImNqYv6A=";
  };

  build-system = [
    python3Packages.hatchling
  ];

  # TODO: look through these dependency groups and remove unnecessary ones. For example, nixpkgs doesn't include test dependencies.
  optional-dependencies = with python3Packages; {
    dev = [
      pytest
      pytest-snapshot
    ];
    rich = [
      rich
    ];
    textual = [
      textual
    ];
    tui = [
      textual
    ];
  };

  pythonImportsCheck = [
    "termaid"
  ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Render Mermaid diagrams in your coding agent";
    homepage = "https://github.com/fasouto/termaid";
    changelog = "https://github.com/fasouto/termaid/blob/${finalAttrs.src.rev}/CHANGELOG.md";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ ];
    mainProgram = "termaid";
  };
})
