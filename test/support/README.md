# Test support modules

Helpers that the test suite shares. `mix.exs` compiles this folder in the test
environment.

- `Panic.Generators`: StreamData generators for users, networks (empty, or with
  dummy models), invocations and models
- `Panic.Fixtures`: one user or network picked from those generators, for tests
  that aren't property tests, and the platform credentials
- `Panic.EngineHelpers`: runs the Oban jobs of a run in the test process. Oban
  is in `:manual` mode, so a run only moves on when a test calls
  `run_next_invocation/0`
- `Panic.ExternalAPIPatches`: replaces the calls to Replicate, OpenAI and Gemini
  with made-up output. A test that runs real models calls `setup/0` in its own
  setup
- `Panic.Test.ArchiverPatches`: replaces the archiver's downloads and S3
  uploads. `test_helper.exs` applies it
- `PanicWeb.Helpers`: signs a user in, for LiveView tests
- `PanicWeb.ApiHelpers`: an admin with an API key, and a connection that uses
  it, for JSON API tests
- `Panic.DataCase` and `PanicWeb.ConnCase`: the cases for tests that use the
  database, and for controllers and LiveViews

[Testing with dummy models](../../docs/testing_with_dummy_models.md) shows how
to write a test that runs a network.
