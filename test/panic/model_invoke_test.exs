defmodule Panic.ModelInvokeTest do
  @moduledoc """
  `Panic.Model.invoke/3` with the platforms patched: what each model asks of
  its platform, and the output and usage it makes of the response.
  """
  use ExUnit.Case, async: true
  use Repatch.ExUnit

  alias Panic.Model
  alias Panic.Platforms.Replicate
  alias Panic.Watcher.Vestaboards

  defp patch_replicate(respond) do
    test = self()

    Repatch.patch(Replicate, :invoke, fn model, input, _token ->
      send(test, {:called, model.path, input})
      {:ok, respond.(model.path), %{"platform" => "replicate", "path" => model.path}}
    end)
  end

  test "a single-call model sends its params and parses its output" do
    patch_replicate(fn _path -> ["https://example.com/a.png", "https://example.com/b.png"] end)

    assert {:ok, "https://example.com/a.png", [%{"path" => "prunaai/p-image"}]} =
             Model.invoke(Model.by_id!("p-image"), "a cat", "token")

    assert_received {:called, "prunaai/p-image", %{prompt: "a cat", aspect_ratio: "16:9"}}
  end

  test "an output a model doesn't recognise is an error, not an output" do
    patch_replicate(fn _path -> %{"unexpected" => true} end)

    assert {:error, "Unexpected model output" <> _} =
             Model.invoke(Model.by_id!("p-image"), "a cat", "token")
  end

  test "a Vestaboard captioner reports the usage of the captioner and the condenser" do
    patch_replicate(fn
      "google/gemini-3-pro" -> ["A long description ", "of a film still."]
      "openai/gpt-5.6-luna" -> "A short caption"
    end)

    assert {:ok, "A short caption", usage} =
             Model.invoke(
               Model.by_id!("gemini-3-flash-film-still"),
               "https://example.com/a.png",
               "token"
             )

    assert Enum.map(usage, & &1["path"]) == [
             "google/gemini-3-pro",
             "openai/gpt-5.6-luna"
           ]
  end

  @tag :capture_log
  test "a Vestaboard captioner trims its own description when the condenser fails" do
    description = String.duplicate("an uncanny ”glowing” orb ", 10)

    Repatch.patch(Replicate, :invoke, fn
      %{path: "openai/gpt-5.6-terra"} = model, _input, _token ->
        {:ok, description, %{"platform" => "replicate", "path" => model.path}}

      %{path: "openai/gpt-5.6-luna"}, _input, _token ->
        {:error, "Prediction aborted"}
    end)

    assert {:ok, caption, [%{"path" => "openai/gpt-5.6-terra"}]} =
             Model.invoke(
               Model.by_id!("claude-sonnet-5-uncanny"),
               "https://example.com/a.png",
               "token"
             )

    assert caption ==
             description
             |> Vestaboards.sanitise()
             |> Vestaboards.trim_to_fit()

    assert Vestaboards.fits?(caption)
  end

  @tag :capture_log
  test "a Vestaboard captioner trims the condenser's caption when cutting it harder fails" do
    caption = String.duplicate("word ", 30)
    test = self()

    Repatch.patch(Replicate, :invoke, fn
      %{path: "google/gemini-3-pro"} = model, _input, _token ->
        {:ok, "A long description of a film still.", %{"platform" => "replicate", "path" => model.path}}

      %{path: "openai/gpt-5.6-luna"} = model, _input, _token ->
        if Process.get(:condensed) do
          send(test, :cut_harder)
          {:error, "Prediction aborted"}
        else
          Process.put(:condensed, true)
          {:ok, caption, %{"platform" => "replicate", "path" => model.path}}
        end
    end)

    assert {:ok, trimmed, usage} =
             Model.invoke(
               Model.by_id!("gemini-3-flash-film-still"),
               "https://example.com/a.png",
               "token"
             )

    assert_received :cut_harder
    assert trimmed == Vestaboards.trim_to_fit(caption)

    assert Enum.map(usage, & &1["path"]) == [
             "google/gemini-3-pro",
             "openai/gpt-5.6-luna"
           ]
  end

  test "a passthrough model makes no calls" do
    assert {:ok, "https://example.com/a.png", []} =
             Model.invoke(
               Model.by_id!("image-reproducer-ii-flux"),
               "https://example.com/a.png",
               "token"
             )
  end
end
