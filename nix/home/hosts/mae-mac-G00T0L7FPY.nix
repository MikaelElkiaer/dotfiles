{
  pkgs,
  homeDirectory,
  ...
}:

{
  home.packages = with pkgs; [
    autossh
    aws-iam-authenticator
    claude-agent-acp # Needed for codecompanion.nvim
    claude-code
    crane
    cilium-cli
    code-review-graph
    grizzly # Grafana manager - with jsonnet support
    hubble # Cilium debugging
    ic
    jsonnet
    jsonnet-bundler
    kubectl-slice
    kubelogin # Azure
    kubelogin-oidc
    oras # OCI registry client
  ];

  home.sessionVariables = {
    XDG_CACHE_HOME = "${homeDirectory}/.cache";
    XDG_CONFIG_HOME = "${homeDirectory}/.config";
    XDG_DATA_HOME = "${homeDirectory}/.local/share";
    XDG_STATE_HOME = "${homeDirectory}/.local/state";
  };
}
