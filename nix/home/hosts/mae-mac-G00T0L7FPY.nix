{
  pkgs,
  homeDirectory,
  ...
}:

let
  # Shadows macOS `open`: new Chrome window, floated in AeroSpace
  openLoginWindow = pkgs.writeShellApplication {
    name = "open";
    runtimeInputs = [ pkgs.aerospace ];
    text = ''
      # The login must still open when AeroSpace is not running
      aerospace layout floating --for-next-detected-window || true
      /usr/bin/open -na "Google Chrome" --args --new-window "$@"
    '';
  };

  # Both kubelogins open the browser by running `open` from PATH
  withLoginWindow =
    pkg:
    pkgs.symlinkJoin {
      inherit (pkg) name;
      paths = [ pkg ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        for bin in $out/bin/*; do
          wrapProgram "$bin" --prefix PATH : ${openLoginWindow}/bin
        done
      '';
    };
in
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
    (withLoginWindow kubelogin) # Azure
    (withLoginWindow kubelogin-oidc)
    oras # OCI registry client
  ];

  home.sessionVariables = {
    # Azure kubelogin: browser instead of device code, overrides `--login` in kubeconfigs
    AAD_LOGIN_METHOD = "interactive";
    XDG_CACHE_HOME = "${homeDirectory}/.cache";
    XDG_CONFIG_HOME = "${homeDirectory}/.config";
    XDG_DATA_HOME = "${homeDirectory}/.local/share";
    XDG_STATE_HOME = "${homeDirectory}/.local/state";
  };
}
