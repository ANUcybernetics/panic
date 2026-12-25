defmodule Panic.Platforms.OpenAITest do
  # sets global app env, so not async
  use ExUnit.Case, async: false

  alias Panic.Platforms.OpenAI

  @model %Panic.Model{
    id: "test",
    path: "gpt-test",
    name: "Test",
    platform: OpenAI,
    input_type: :text,
    output_type: :text
  }

  setup do
    Application.put_env(:panic, :openai_req_options, plug: {Req.Test, OpenAI})
    on_exit(fn -> Application.delete_env(:panic, :openai_req_options) end)
  end

  test "sends the input to the chat completions API, and returns the reply and its usage" do
    test = self()

    Req.Test.stub(OpenAI, fn conn ->
      send(test, {:request, conn})

      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"content" => "a dog"}}],
        "usage" => %{"prompt_tokens" => 12, "completion_tokens" => 3}
      })
    end)

    assert OpenAI.invoke(@model, "a cat", "token") ==
             {:ok, "a dog",
              %{
                "platform" => "openai",
                "path" => "gpt-test",
                "input_token_count" => 12,
                "output_token_count" => 3
              }}

    assert_received {:request, conn}
    assert {conn.method, conn.request_path} == {"POST", "/v1/chat/completions"}
    assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer token"]
    assert conn.body_params["model"] == "gpt-test"
    assert %{"role" => "user", "content" => "a cat"} = List.last(conn.body_params["messages"])
  end

  test "returns the API's error message" do
    Req.Test.stub(OpenAI, fn conn ->
      conn
      |> Plug.Conn.put_status(401)
      |> Req.Test.json(%{"error" => %{"message" => "Incorrect API key"}})
    end)

    assert OpenAI.invoke(@model, "a cat", "token") == {:error, "Incorrect API key"}
  end

  test "returns an outage's bare error page as an error, so the run can recover" do
    Req.Test.stub(OpenAI, &Plug.Conn.send_resp(&1, 502, "Bad gateway"))

    assert OpenAI.invoke(@model, "a cat", "token") == {:error, "OpenAI returned 502"}
  end

  test "returns a transport error" do
    Req.Test.stub(OpenAI, &Req.Test.transport_error(&1, :timeout))

    assert {:error, %Req.TransportError{reason: :timeout}} =
             OpenAI.invoke(@model, "a cat", "token")
  end
end
