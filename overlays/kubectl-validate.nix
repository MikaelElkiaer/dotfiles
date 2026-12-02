# FIXME: 2026-11-12 kubectl-validate 0.0.4 hangs under Go 1.27
# (encoding/json v2 + vendored kube-openapi SemanticError.Is
# recursion), drop once upstream bumps kube-openapi or nixpkgs fixes it
#
# https://hydra.nixos.org/build/352408519
final: prev: {
  kubectl-validate = prev.kubectl-validate.override {
    buildGoModule = prev.buildGo126Module;
  };
}
