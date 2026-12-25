defmodule Panic.Platforms.GeminiTest do
  # sets global app env, so not async
  use ExUnit.Case, async: false

  alias Panic.Platforms.Gemini

  @model %Panic.Model{
    id: "test",
    path: "gemini-test",
    name: "Test",
    platform: Gemini,
    input_type: :audio,
    output_type: :text
  }

  setup do
    Application.put_env(:panic, :gemini_req_options, plug: {Req.Test, Gemini})
    on_exit(fn -> Application.delete_env(:panic, :gemini_req_options) end)

    # the audio is fetched without those options, so it needs a real server
    server =
      start_supervised!(
        {Bandit,
         plug: fn
           %{request_path: "/clip.ogg"} = conn, _options ->
             Plug.Conn.send_resp(conn, 200, "ogg bytes")

           conn, _options ->
             Plug.Conn.send_resp(conn, 404, "")
         end,
         ip: :loopback,
         port: 0,
         startup_log: false}
      )

    {:ok, {_address, port}} = ThousandIsland.listener_info(server)

    %{input: %{audio_file: "http://localhost:#{port}/clip.ogg", prompt: "describe this"}}
  end

  test "sends the audio and prompt, and returns the reply and its usage", %{input: input} do
    test = self()

    Req.Test.stub(Gemini, fn conn ->
      send(test, {:request, conn})

      Req.Test.json(conn, %{
        "candidates" => [%{"content" => %{"parts" => [%{"text" => "a dog barking"}]}}],
        "usageMetadata" => %{
          "promptTokenCount" => 40,
          "candidatesTokenCount" => 5,
          "thoughtsTokenCount" => 2
        }
      })
    end)

    assert Gemini.invoke(@model, input, "key123") ==
             {:ok, "a dog barking",
              %{
                "platform" => "gemini",
                "path" => "gemini-test",
                "input_token_count" => 40,
                "output_token_count" => 7
              }}

    assert_received {:request, conn}

    assert {conn.method, conn.request_path} ==
             {"POST", "/v1beta/models/gemini-test:generateContent"}

    assert conn.query_params["key"] == "key123"

    assert %{"parts" => [%{"inline_data" => audio}, %{"text" => "describe this"}]} =
             conn.body_params["contents"]

    assert audio == %{"mime_type" => "audio/ogg", "data" => Base.encode64("ogg bytes")}
  end

  test "returns the API's error message", %{input: input} do
    Req.Test.stub(Gemini, fn conn ->
      conn
      |> Plug.Conn.put_status(400)
      |> Req.Test.json(%{"error" => %{"message" => "API key not valid"}})
    end)

    assert Gemini.invoke(@model, input, "key123") == {:error, "API key not valid"}
  end

  test "returns audio that can't be fetched as an error, so the run can recover", %{input: input} do
    input = Map.update!(input, :audio_file, &String.replace(&1, "clip", "missing"))

    assert Gemini.invoke(@model, input, "key123") == {:error, "Fetching the audio returned 404"}
  end

  test "returns a transport error", %{input: input} do
    Req.Test.stub(Gemini, &Req.Test.transport_error(&1, :timeout))

    assert {:error, %Req.TransportError{reason: :timeout}} =
             Gemini.invoke(@model, input, "key123")
  end
end
