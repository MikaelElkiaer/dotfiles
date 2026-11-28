{
  buildGoModule,
}:

buildGoModule {
  pname = "recall";
  version = "0-unstable";
  __structuredAttrs = true;

  # NOTE: Local source until it moves to its own repo
  src = ../../../../../tools/recall;

  vendorHash = "sha256-sULOJKCnZ9nS/EVH8Q4MhH7U9zdrcruxCKI6HqP/1a4=";

  ldflags = [ "-s" ];

  meta = {
    description = "One fzf finder over shell history and bash snippets";
    mainProgram = "recall";
  };
}
