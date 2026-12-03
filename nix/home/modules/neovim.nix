{ config, pkgs, ... }:

{
  home.file = {
    ".config/nvim" = {
      recursive = true;
      source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Repositories/GitHub/nvim-config";
    };
  };

  home.packages = with pkgs; [
    neovim
    nvimpager
    # # LSP
    bash-language-server
    dockerfile-language-server
    gopls
    helm-ls
    jsonnet-language-server
    lua-language-server
    marksman # Markdown
    nil # Nix
    python313Packages.python-lsp-server
    vscode-langservers-extracted
    # roslyn-ls # WARN: Currently broken
    terraform-lsp
    typescript-language-server
    yaml-language-server
    # Linter
    # hadolint #WARN: Currently broken
    htmlhint
    markdownlint-cli2
    yamllint
    # # Formatter
    # csharpier #WARN: Currently broken
    mdformat
    nixfmt
    js-beautify
    prettierd
    shfmt
    stylua
    taplo # TOML
    termaid # Mermaid ascii renderer
    xmlformat
    # # Treesitter
    gcc # needed for auto install
    # tree-sitter # WARN: Out-of-date, using brew for now
    # # DAP
    delve # Go
  ];
}
