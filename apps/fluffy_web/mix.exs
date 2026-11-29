defmodule FluffyWeb.MixProject do
  use Mix.Project

  def project do
    [
      app: :fluffy_web,
      version: "0.1.0",
      build_path: "../../_build",
      config_path: "../../config/config.exs",
      deps_path: "../../deps",
      lockfile: "../../mix.lock",
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: [&String.starts_with?(&1, "test/support/")],
      # Phoenix 1.8's code reloader expects to be registered as a Mix listener.
      listeners: [Phoenix.CodeReloader],
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps()
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {FluffyWeb.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  # Specifies which paths to compile per environment.
  # test/support is loaded explicitly by test_helper.exs. Under Elixir 1.20,
  # compiling it through elixirc_paths leaves it unavailable when Mix loads
  # the *_test.exs files.
  defp elixirc_paths(:test), do: ["lib"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:phoenix, "~> 1.8.17"},
      {:phoenix_ecto, "~> 4.7"},
      {:phoenix_html, "~> 4.4"},
      {:phoenix_view, "~> 2.0"},
      {:phoenix_live_reload, "~> 1.7", only: :dev},
      {:phoenix_live_view, "~> 1.2", override: true},
      {:floki, "~> 0.38", only: :test},
      {:phoenix_live_dashboard, "~> 0.9"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.5", runtime: Mix.env() == :dev},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.1.1",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      {:telemetry_metrics, "~> 1.2"},
      {:telemetry_poller, "~> 1.3"},
      # Keep Gettext on 0.26; Gettext 1.0 changes the backend declaration API.
      {:gettext, "~> 0.26"},
      {:cbc_data, in_umbrella: true},
      {:water_weeds, in_umbrella: true},
      {:jason, "~> 1.4"},
      {:bandit, "~> 1.15"},
      {:tzdata, "~> 1.2"},
      {:csv, "~> 3.2"},
      {:swoosh, "~> 1.30"},
      {:gen_smtp, "~> 1.2"},
      {:dotenvy, "~> 0.8"},
      {:sentry, "~> 14.1"},
      {:req, "~> 0.7"},
      {:nimble_csv, "~> 1.2"},
      {:ueberauth, "~> 0.11"},
      {:ueberauth_oidcc, "~> 0.5"},
      {:oidcc, "~> 3.9"},
      {:jose, "~> 1.11"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "assets.setup", "assets.build"],
      test: [
        "ecto.create --quiet -r CbcData.Repo",
        "ecto.migrate --quiet -r CbcData.Repo",
        "test"
      ],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["tailwind fluffy_web", "esbuild fluffy_web"],
      "assets.deploy": [
        "tailwind fluffy_web --minify",
        "esbuild fluffy_web --minify",
        "phx.digest"
      ]
    ]
  end
end
