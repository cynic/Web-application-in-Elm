import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
# config :fluffy, Fluffy.Repo,
#   username: "postgres",
#   password: "postgres",
#   hostname: "localhost",
#   database: "fluffy_test#{System.get_env("MIX_TEST_PARTITION")}",
#   pool: Ecto.Adapters.SQL.Sandbox,
#   pool_size: System.schedulers_online() * 2

# Do not start OIDC discovery workers during tests. The callback logic is
# tested with a fabricated Ueberauth.Auth struct instead of a live provider.
config :ueberauth_oidcc, :issuers, []

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :fluffy_web, FluffyWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "tgrcpulF2iUDZr14jaHFyCWtthy3ZrDa1rfctSoQJ/NwjR219z/d4VE0ySvVslPE",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# In test we don't send emails
config :fluffy_web, FluffyWeb.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true
