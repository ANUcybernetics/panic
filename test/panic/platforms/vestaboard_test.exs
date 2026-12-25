defmodule Panic.Platforms.VestaboardTest do
  # sets global app env, so not async
  use ExUnit.Case, async: false

  alias Panic.Platforms.Vestaboard

  setup do
    Application.put_env(:panic, :vestaboard_req_options,
      plug: {Req.Test, Vestaboard},
      retry: false
    )

    Application.put_env(:panic, :disable_vestaboard, false)

    on_exit(fn ->
      Application.put_env(:panic, :disable_vestaboard, true)
      Application.delete_env(:panic, :vestaboard_req_options)
    end)
  end

  test "posts the text with the board's token, and returns the message's id" do
    test = self()

    Req.Test.stub(Vestaboard, fn conn ->
      send(test, {:request, conn})
      Req.Test.json(conn, %{"id" => "message-1"})
    end)

    assert Vestaboard.send_text("hello", "board-token") == {:ok, "message-1"}

    assert_received {:request, conn}
    assert {conn.method, conn.host, conn.request_path} == {"POST", "cloud.vestaboard.com", "/"}
    assert Plug.Conn.get_req_header(conn, "x-vestaboard-token") == ["board-token"]
    assert conn.body_params == %{"text" => "hello"}
  end

  @tag :capture_log
  test "returns an API error" do
    Req.Test.stub(Vestaboard, &Plug.Conn.send_resp(&1, 401, ""))

    assert Vestaboard.send_text("hello", "board-token") == {:error, :client_error}
  end

  # raising would have Oban retry, and put stale text on the board
  @tag :capture_log
  test "returns an unexpected response as an error" do
    Req.Test.stub(Vestaboard, &Plug.Conn.send_resp(&1, 502, "Bad gateway"))

    assert Vestaboard.send_text("hello", "board-token") == {:error, {:unexpected_response, 502}}
  end

  @tag :capture_log
  test "returns a transport error" do
    Req.Test.stub(Vestaboard, &Req.Test.transport_error(&1, :timeout))

    assert {:error, %Req.TransportError{reason: :timeout}} =
             Vestaboard.send_text("hello", "board-token")
  end
end
