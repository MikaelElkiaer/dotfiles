{
  buildGoModule,
}:

buildGoModule {
  pname = "recall";
  version = "0-unstable";
  __structuredAttrs = true;

  # NOTE: Local source until it moves to its own repo
  src = ../tools/recall;

  vendorHash = "sha256-3um8dMIGFVymu9dBNWxw9s844RSu2NIYmveVONZcHbI=";

  ldflags = [ "-s" ];

  meta = {
    description = "One fzf finder over shell history and bash snippets";
    mainProgram = "recall";
  };
}
