{ pkgs, ... }:

let
  # Pinned rather than inherited from nixpkgs so every developer and CI run
  # uses the same Elixir/Erlang pair.
  elixir = pkgs.beam.packages.erlang_28.elixir_1_20;
in
{
  languages.elixir = {
    enable = true;
    package = elixir;
  };

  languages.elm.enable = true;

  languages.javascript = {
    enable = true;
    package = pkgs.nodejs_26;
    npm.enable = true;
  };

  packages = [
    pkgs.postgresql_18
    pkgs.mongodb-ce
  ];

  services.postgres = {
    enable = true;
    package = pkgs.postgresql_18;
    port = 5433;
    listen_addresses = "127.0.0.1";

    # PostGIS lives in PostgreSQL 18's package set.
    extensions = ps: [ ps.postgis ];

    initialDatabases = [
      {
        name = "cbc_dev";
        initialSQL = "CREATE EXTENSION IF NOT EXISTS postgis;";
      }
      {
        name = "cbc_test";
        initialSQL = "CREATE EXTENSION IF NOT EXISTS postgis;";
      }
    ];
  };

  # Transitional: the legacy Phoenix application still reads MongoDB/GridFS.
  services.mongodb = {
    enable = true;
    additionalArgs = [
      "--port"
      "27017"
      "--noauth"
    ];
  };

  env = {
    MIX_ENV = "dev";
  };

  # We use SecretSpec's dotenv provider, not devenv's separate dotenv module.
  dotenv.disableHint = true;

  processes.phoenix = {
    exec = "secretspec run -- mix phx.server";
    after = [
      "devenv:processes:postgres"
      # The MongoDB service does not expose a readiness probe.
      "devenv:processes:mongodb@started"
    ];
  };

  enterShell = ''
    echo "CBC development environment"
    echo "  PostgreSQL: postgres://$USER@127.0.0.1:5433/cbc_dev"
    echo "  Phoenix:    http://localhost:4000"
  '';
}
