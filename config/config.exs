# This file is responsible for configuring your umbrella
# and **all applications** and their dependencies with the
# help of the Config module.
#
# Note that all applications in your umbrella share the
# same configuration and dependencies, which is why they
# all use the same configuration file. If you want different
# configurations or dependencies per app, it is best to
# move said applications out of the umbrella.
import Config

# Configure Mix tasks and generators
# config :water_weeds,
#   ecto_repos: [WaterWeeds.Repo]

# Configures the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :water_weeds, WaterWeeds.Mailer, adapter: Swoosh.Adapters.Local

config :fluffy_web,
  # ecto_repos: [Fluffy.Repo],
  generators: [context_app: :fluffy]

config :cbc_data,
  ecto_repos: [CbcData.Repo],
  # Production remains on Mongo until the ETL has been validated. Dev and
  # test use the SQL compatibility layer.
  backend: :mongo

config :geo_postgis, json_library: Jason

# Google is configured as an OpenID Connect provider. Client credentials and
# the redirect URI are supplied at runtime in config/runtime.exs.
config :ueberauth_oidcc, :issuers, [
  %{
    name: :google,
    issuer: "https://accounts.google.com"
  }
]

config :ueberauth, Ueberauth,
  providers: [
    google: {
      Ueberauth.Strategy.Oidcc,
      # Google expands the short `profile` and `email` aliases into these
      # canonical URI scopes. Requesting the URIs keeps validate_scopes strict.
      issuer: :google,
      scopes: [
        "openid",
        "https://www.googleapis.com/auth/userinfo.profile",
        "https://www.googleapis.com/auth/userinfo.email"
      ],
      userinfo: true,
      validate_scopes: true,
      callback_path: "/auth/google/callback",
      uid_field: "email"
    }
  ]

# Configures the endpoint
config :fluffy_web, FluffyWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: FluffyWeb.ErrorHTML, json: FluffyWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: FluffyWeb.PubSub,
  live_view: [signing_salt: "q0XRn+PZ"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.17.11",
  fluffy_web: [
    args:
      ~w(js/app.js --bundle --target=es2017 --outdir=../priv/static/assets --external:/fonts/* --external:/images/*),
    cd: Path.expand("../apps/fluffy_web/assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "3.4.3",
  fluffy_web: [
    args: ~w(
      --config=tailwind.config.js
      --input=css/app.css
      --output=../priv/static/assets/app.css
    ),
    cd: Path.expand("../apps/fluffy_web/assets", __DIR__)
  ]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Enable time zone conversions
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
