{
  pkgs,
  homeDirectory,
  ...
}:

{
  home.packages = with pkgs; [
    ansible
    autossh
    aws-iam-authenticator
    awscli2
    claude-agent-acp # Needed for codecompanion.nvim
    claude-code
    crane
    cilium-cli
    code-review-graph
    google-cloud-sdk
    grizzly # Grafana manager - with jsonnet support
    hubble # Cilium debugging
    ic
    jsonnet
    jsonnet-bundler
    kubectl-slice
    kubelogin # Azure
    kubelogin-oidc
    oras # OCI registry client
    vault-bin
    vault-medusa
    velero
  ];

  home.sessionVariables = {
    XDG_CACHE_HOME = "${homeDirectory}/.cache";
    XDG_CONFIG_HOME = "${homeDirectory}/.config";
    XDG_DATA_HOME = "${homeDirectory}/.local/share";
    XDG_STATE_HOME = "${homeDirectory}/.local/state";
  };
}
