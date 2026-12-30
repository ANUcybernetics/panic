defmodule Panic.MixProject do
  use Mix.Project

  def project do
    [
      app: :panic,
      version: "3.0.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:ash_signals, :phoenix_live_view] ++ Mix.compilers(),
      listeners: [Phoenix.CodeReloader],
      start_permanent: Mix.env() == :prod,
      consolidate_protocols: Mix.env() != :dev,
      aliases: aliases(),
      deps: deps(),
      usage_rules: usage_rules(),
      hex: [
        ignore_advisories: [
          # assent: only affects Sign in with Apple, which this app doesn't offer.
          # ash_authentication 4 holds assent below the fixed version.
          "CVE-2026-117656",
          # cloak: only affects its AES-CTR cipher, and Panic.Vault uses AES-GCM
          "CVE-2026-95105"
        ]
      ],
      releases: [
        panic: [
          priv_patterns: ["priv/static/**", "priv/repo/**"]
        ]
      ]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Panic.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:open_api_spex, "~> 3.22"},
      {:ash_json_api, "~> 1.7"},
      {:ash_oban, "~> 0.10"},
      {:oban, "~> 2.24"},
      {:sourceror, "~> 1.8", only: [:dev, :test]},
      {:repatch, "~> 1.0"},
      {:usage_rules, "~> 1.2", only: [:dev, :test]},
      {:igniter, "~> 0.5", only: [:dev, :test]},
      {:phoenix_test, "~> 0.3", only: :test},
      {:phoenix, "~> 1.8"},
      {:phoenix_ecto, "~> 4.4"},
      {:ash, "~> 3.36"},
      {:ash_sqlite, "~> 0.3"},
      {:ash_phoenix, "~> 2.0"},
      {:ecto_sql, "~> 3.10"},
      {:ecto_sqlite3, ">= 0.0.0"},
      {:phoenix_html, "~> 4.0"},
      {:phoenix_live_reload, "~> 1.5", only: :dev},
      {:phoenix_live_view, "~> 1.2"},
      {:floki, "~> 0.38"},
      {:phoenix_live_dashboard, "~> 0.9"},
      {:esbuild, "~> 0.8", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.2", runtime: Mix.env() == :dev},
      {:heroicons,
       github: "tailwindlabs/heroicons", tag: "v2.2.0", sparse: "optimized", app: false, compile: false, depth: 1},
      {:finch, "~> 0.18"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dns_cluster, "~> 0.2"},
      {:bandit, "~> 1.12"},
      {:req, "~> 0.5"},
      {:req_s3, "~> 0.2"},
      {:ash_authentication, "~> 4.0"},
      {:ash_cloak, "~> 0.4"},
      {:cloak, "~> 1.1"},
      {:ash_authentication_phoenix, "~> 2.7"},
      {:picosat_elixir, "~> 0.2"},
      {:recon, "~> 2.5"},
      {:styler, "~> 1.0", only: [:dev, :test], runtime: false},
      {:mdex, "~> 0.7"},
      {:qr_code, "~> 3.1"}
    ]
  end

  # `mix usage_rules.sync` (part of `mix setup`) writes these into AGENTS.md and
  # .claude/skills, which is gitignored
  defp usage_rules do
    [
      file: "AGENTS.md",
      skills: [
        location: ".claude/skills",
        build: [
          "ash-framework": [
            description:
              "Load before changing or debugging anything in lib/panic/ (modules that use Ash.Resource or Ash.Domain): actions, changes, policies, signals, AshOban triggers, AshSqlite migrations, AshAuthentication, AshPhoenix forms, or an Ash.Error.* in test output.",
            usage_rules: [:ash, :ash_oban, :ash_phoenix, :ash_authentication, :ash_json_api]
          ],
          "phoenix-framework": [
            description:
              "Load before changing or debugging anything in lib/panic_web/: LiveViews, function components, HEEx templates, the router, controllers or PubSub broadcasts.",
            usage_rules: [:phoenix]
          ],
          "use-mdex": [
            description:
              "Load before rendering or parsing Markdown with MDEx: MDEx.to_html, to_heex or the ~MD sigil, syntax highlighting, sanitising or extensions.",
            usage_rules: [:mdex]
          ]
        ]
      ]
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      # npm goes before anything that compiles: the compiler links the colocated
      # hooks to assets/node_modules only if it's there
      setup: [
        "deps.get",
        "cmd --cd assets npm ci",
        "ecto.setup",
        "assets.setup",
        "assets.build",
        "usage_rules.sync --yes"
      ],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ash.setup --quiet", "test"],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["tailwind panic", "esbuild panic"],
      "assets.deploy": [
        "tailwind panic --minify",
        "esbuild panic --minify",
        "phx.digest"
      ],
      "ash.setup": ["ash.setup", "run priv/repo/seeds.exs"]
    ]
  end
end
