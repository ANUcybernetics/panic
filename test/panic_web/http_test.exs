defmodule PanicWeb.HttpTest do
  @moduledoc """
  Requests over a real socket. The other tests call the endpoint directly and
  stub the services the app calls, so only these fail when an update to Bandit,
  Finch or Mint stops the app serving pages or calling other services.
  """

  use PanicWeb.ConnCase, async: false

  defp serve(options) do
    server = start_supervised!({Bandit, [ip: :loopback, port: 0, startup_log: false] ++ options})
    {:ok, {_address, port}} = ThousandIsland.listener_info(server)
    port
  end

  test "serves a page, and upgrades to LiveView's socket" do
    port = serve(plug: @endpoint)

    page = Req.get!("http://localhost:#{port}/sign-in", retry: false)
    assert page.status == 200
    assert page.body =~ "data-phx-main"

    {:ok, conn} = Mint.HTTP.connect(:http, "localhost", port)

    {:ok, conn, _ref} =
      Mint.HTTP.request(
        conn,
        "GET",
        "/live/websocket?vsn=2.0.0",
        [
          {"connection", "upgrade"},
          {"upgrade", "websocket"},
          {"sec-websocket-version", "13"},
          {"sec-websocket-key", Base.encode64(:crypto.strong_rand_bytes(16))}
        ],
        nil
      )

    assert_receive message, 1000
    assert {:ok, _conn, [{:status, _ref, 101} | _rest]} = Mint.HTTP.stream(conn, message)
  end

  test "makes requests over TLS, and only to a server it can verify" do
    # TLS 1.3 won't take the SHA-1 signatures these certificates get by default
    certificate = [digest: :sha256, key: {:namedCurve, :secp256r1}]
    chain = %{root: certificate, intermediates: [], peer: certificate}

    %{server_config: server, client_config: client} =
      :public_key.pkix_test_data(%{server_chain: chain, client_chain: chain})

    port =
      serve(
        plug: fn conn, _options -> Plug.Conn.send_resp(conn, 200, "over TLS") end,
        scheme: :https,
        thousand_island_options: [
          transport_options: Keyword.take(server, [:cert, :key, :cacerts])
        ]
      )

    # the test certificate is made out to this machine's own name
    hostname = to_string(:net_adm.localhost())
    request = Req.new(url: "https://localhost:#{port}/", retry: false)

    trusted = [hostname: hostname, transport_opts: [cacerts: client[:cacerts]]]
    assert Req.get!(request, connect_options: trusted).body == "over TLS"

    assert {:error, %Req.TransportError{reason: {:tls_alert, {:unknown_ca, _detail}}}} =
             Req.get(request, connect_options: [hostname: hostname])
  end
end
