{
  lib,
  python3Packages,
  fetchFromGitHub,
  nix-update-script,
}:

let
  pyPkgs =
    # fastmcp 3 needs the mcp 1.x SDK, fastmcp 4 the 2.x one
    if python3Packages ? mcp_1 && lib.versionOlder python3Packages.fastmcp.version "4" then
      python3Packages.overrideScope (
        pySelf: pyPrev: {
          mcp = pyPrev.mcp_1;
          fastmcp-slim = pyPrev.fastmcp-slim.override { mcp = pyPrev.mcp_1; };
        }
      )
    else
      python3Packages;
in
pyPkgs.buildPythonApplication (finalAttrs: {
  pname = "code-review-graph";
  version = "2.4.0.1";
  pyproject = true;
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "tirth8205";
    repo = "code-review-graph";
    tag = "v${finalAttrs.version}";
    hash = "sha256-j4ZEQyydtcT9XTA1xvim3yT/2hXTcL5HQBoRCmh9tUM=";
  };

  # shortcut: upstream raises floors faster than nixpkgs bumps, so all bounds are ignored, including
  # security floors (mcp, fastmcp: HTTP/OAuth); restore them before using `serve --http`
  pythonRelaxDeps = true;

  postPatch = ''
    substituteInPlace code_review_graph/parser.py \
      --replace-fail 'env=_parser_probe_env(),' 'env=dict(os.environ, PYTHONPATH=os.pathsep.join(sys.path)),'
  '';

  build-system = [
    pyPkgs.hatchling
  ];

  dependencies = with pyPkgs; [
    anyio
    fastmcp
    mcp
    networkx
    pyyaml
    tomli
    tree-sitter
    tree-sitter-language-pack
    watchdog
  ];

  optional-dependencies = with pyPkgs; {
    all = [
      code-review-graph
    ];
    browser-test = [
      playwright
      pytest-playwright
    ];
    communities = [
      igraph
    ];
    dev = [
      mypy
      pytest
      pytest-asyncio
      pytest-cov
      ruff
      tomli
    ];
    embeddings = [
      numpy
      sentence-transformers
    ];
    enrichment = [
      jedi
    ];
    eval = [
      matplotlib
      pyyaml
    ];
    google-embeddings = [
      google-genai
    ];
    wiki = [
      ollama
    ];
  };

  pythonImportsCheck = [
    "code_review_graph"
    # Registers all tools with fastmcp, so catches incompatible relaxed deps
    "code_review_graph.main"
  ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Local-first code intelligence graph for MCP and CLI. Builds a persistent map of your codebase so AI coding tools read only what matters, with benchmarked context reductions on reviews and large-repo workflows";
    homepage = "https://github.com/tirth8205/code-review-graph";
    changelog = "https://github.com/tirth8205/code-review-graph/blob/${finalAttrs.src.rev}/CHANGELOG.md";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ ];
    mainProgram = "code-review-graph";
  };
})
