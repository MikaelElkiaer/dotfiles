{
  lib,
  python3Packages,
  fetchFromGitHub,
  nix-update-script,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "termaid";
  version = "0.16.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "fasouto";
    repo = "termaid";
    tag = "v${finalAttrs.version}";
    hash = "sha256-3wgw5ildwVHnJ1JcYlEQnl9GZOie1PWunNPgdYZO4hM=";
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
