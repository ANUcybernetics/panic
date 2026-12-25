defmodule Panic.Engine.FootprintTest do
  use ExUnit.Case, async: true

  alias Panic.Engine.Footprint
  alias Panic.Model

  # models the Vestaboard captioners and image reproducer call besides their own
  @helper_paths ~w(openai/gpt-5.6-luna black-forest-labs/flux-schnell)

  test "every model in use has a price" do
    unpriced =
      for model <- Model.all(deprecated: false),
          platform = model.platform |> Module.split() |> List.last() |> String.downcase(),
          not Footprint.priced?(platform, model.path),
          do: model.id

    assert unpriced == []
    assert Enum.all?(@helper_paths, &Footprint.priced?("replicate", &1))
  end

  test "a GPU-time model costs its hardware's rate and uses part of its board power" do
    # 100 s on an L40S: $0.000975/s, and 350 W × 0.45 (decoding) × PUE 1.2
    assert %{cost_usd: cost, energy_wh: energy} =
             Footprint.estimate([
               %{"platform" => "replicate", "path" => "zsxkib/molmo-7b", "predict_time" => 100}
             ])

    assert_in_delta cost, 0.0975, 1.0e-9
    assert_in_delta energy, 5.25, 1.0e-9
  end

  test "an image model costs its price per image" do
    usage = %{
      "platform" => "replicate",
      "path" => "prunaai/p-image",
      "image_output_count" => 2
    }

    assert %{cost_usd: cost, energy_wh: energy} = Footprint.estimate([usage])
    assert_in_delta cost, 0.01, 1.0e-9
    assert_in_delta energy, 0.3, 1.0e-9
  end

  test "a language model costs its price per token, on Replicate or directly" do
    usage = %{"input_token_count" => 1_000_000, "output_token_count" => 100_000}

    assert %{cost_usd: replicate} =
             Footprint.estimate([
               Map.merge(usage, %{"platform" => "replicate", "path" => "google/gemini-3-pro"})
             ])

    assert %{cost_usd: direct} =
             Footprint.estimate([
               Map.merge(usage, %{"platform" => "openai", "path" => "gpt-5.6-luna"})
             ])

    assert_in_delta replicate, 3.2, 1.0e-9
    assert_in_delta direct, 0.32, 1.0e-9
  end

  test "OpenAI's text models have a price per call on Replicate, which doesn't report their tokens" do
    luna = %{"platform" => "replicate", "path" => "openai/gpt-5.6-luna", "predict_time" => 3}
    terra = %{luna | "path" => "openai/gpt-5.6-terra"}

    assert Footprint.estimate([luna]) == %{cost_usd: 0.001, energy_wh: 0.17}
    assert Footprint.estimate([terra]) == %{cost_usd: 0.004, energy_wh: 0.3}
  end

  test "a small language model uses less energy per token than a frontier one" do
    tokens = %{
      "platform" => "gemini",
      "input_token_count" => 1000,
      "output_token_count" => 100
    }

    small = Footprint.estimate([Map.put(tokens, "path", "gemini-2.5-flash")])
    frontier = Footprint.estimate([Map.put(tokens, "path", "gemini-2.5-pro")])

    assert_in_delta small.energy_wh, 0.08, 1.0e-9
    assert_in_delta frontier.energy_wh, 0.26, 1.0e-9
  end

  test "sums the calls of a multi-call model" do
    tokens = %{"input_token_count" => 1000, "output_token_count" => 100}
    describe = Map.merge(%{"platform" => "replicate", "path" => "google/gemini-3-pro"}, tokens)
    condense = %{"platform" => "replicate", "path" => "openai/gpt-5.6-luna"}

    [first, second] = Enum.map([describe, condense], &Footprint.estimate([&1]))
    both = Footprint.estimate([describe, condense])

    assert_in_delta both.cost_usd, first.cost_usd + second.cost_usd, 1.0e-9
    assert_in_delta both.energy_wh, first.energy_wh + second.energy_wh, 1.0e-9
  end

  test "can't estimate an unpriced model, or one that didn't report what it's billed on" do
    unpriced = %{"platform" => "replicate", "path" => "someone/unknown", "predict_time" => 1}
    no_time = %{"platform" => "replicate", "path" => "zsxkib/molmo-7b"}
    priced = %{"platform" => "replicate", "path" => "prunaai/p-image"}

    assert Footprint.estimate([priced, unpriced]) == %{cost_usd: nil, energy_wh: nil}
    assert Footprint.estimate([no_time]) == %{cost_usd: nil, energy_wh: nil}
  end

  test "dummy models and passthroughs cost nothing" do
    assert Footprint.estimate([%{"platform" => "dummy", "path" => "dummy/text-to-text"}]) ==
             %{cost_usd: 0.0, energy_wh: 0.0}

    assert Footprint.estimate([]) == %{cost_usd: 0.0, energy_wh: 0.0}
  end
end
