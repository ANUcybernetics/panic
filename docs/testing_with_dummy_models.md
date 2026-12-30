# Testing with dummy models

`Panic.Platforms.Dummy` has a model for every pair of input and output types.
They make no network requests and need no API key, and the same input always
gives the same output.

| Model       | Input | Output | Returns                                                               |
| ----------- | ----- | ------ | --------------------------------------------------------------------- |
| `dummy-t2t` | text  | text   | `DUMMY_TEXT:` and the input reversed                                  |
| `dummy-t2i` | text  | image  | `https://dummy-images.test/<hash>.png`                                |
| `dummy-t2a` | text  | audio  | `https://dummy-audio.test/<hash>.ogg`                                 |
| `dummy-i2t` | image | text   | `DUMMY_CAPTION:` and a hash                                           |
| `dummy-i2i` | image | image  | `https://dummy-images.test/transformed_<hash>.png`                    |
| `dummy-i2a` | image | audio  | `https://dummy-audio.test/from_image_<hash>.ogg`                      |
| `dummy-a2t` | audio | text   | `DUMMY_TRANSCRIPT:` and a hash, or `DUMMY_DESCRIPTION:` with a prompt |
| `dummy-a2i` | audio | image  | `https://dummy-images.test/from_audio_<hash>.png`                     |
| `dummy-a2a` | audio | audio  | `https://dummy-audio.test/transformed_<hash>.ogg`                     |

## Runs

`Panic.Fixtures.network_with_dummy_models/1` makes a network of one to five
dummy models. To choose the models yourself:

```elixir
user = Panic.Fixtures.user()

network =
  user
  |> Panic.Fixtures.network()
  |> Panic.Engine.update_models!(["dummy-t2i", "dummy-i2t"], actor: user)

invocation = Panic.Engine.start_run!(network, "a cat on a mat", actor: user)
Panic.EngineHelpers.run_next_invocation()

%{output: output} = Ash.reload!(invocation, authorize?: false)
assert String.starts_with?(output, "https://dummy-images.test/")
```

Oban runs in `:manual` mode in tests, so a run moves on by one invocation each
time the test calls `run_next_invocation/0`.

For property tests, `Panic.Generators.model/1` picks from the dummy models when
at least three of them match its filters, and from all the models otherwise.
`Panic.Generators.real_model/1` leaves the dummy models out.

`Panic.Platforms.Dummy.invoke_with_errors/4` fails a given number of times
before it succeeds, or fails every time, for testing retries.

## Real models

The tests that call Replicate, OpenAI, Gemini or S3 have the `apikeys` tag, and
`test_helper.exs` leaves them out. To run the platform tests, which call every
model and cost money, set the keys and include the tag:

```bash
REPLICATE_API_TOKEN=... OPENAI_API_KEY=... GOOGLE_AI_STUDIO_TOKEN=... \
  mise exec -- mix test --include apikeys test/panic/platforms_test.exs
```
