defmodule Panic.Engine.ArchiverTest do
  # the S3 tests set environment variables
  use ExUnit.Case, async: false
  use Repatch.ExUnit

  alias Panic.Engine.Archiver
  alias Panic.Engine.Invocation

  @moduletag :capture_log

  describe "convert_file/2" do
    test "webp files require no conversion" do
      # Create a temporary webp file
      temp_file = Path.join(System.tmp_dir(), "test_#{System.unique_integer()}.webp")
      File.write!(temp_file, "fake webp content")

      assert {:ok, ^temp_file} = Archiver.convert_file(temp_file, "output")

      File.rm(temp_file)
    end

    test "webm files require no conversion" do
      # Create a temporary webm file
      temp_file = Path.join(System.tmp_dir(), "test_#{System.unique_integer()}.webm")
      File.write!(temp_file, "fake webm content")

      assert {:ok, ^temp_file} = Archiver.convert_file(temp_file, "output")

      File.rm(temp_file)
    end

    test "unsupported file formats return error" do
      # Create a temporary file with unsupported extension
      temp_file = Path.join(System.tmp_dir(), "test_#{System.unique_integer()}.txt")
      File.write!(temp_file, "some text content")

      assert {:error, "Unsupported file format: .txt"} =
               Archiver.convert_file(temp_file, "output")

      File.rm(temp_file)
    end

    test "converts a PNG image to WebP" do
      image = tmp_path("png")
      {_, 0} = System.cmd("convert", ["-size", "8x8", "xc:red", image])
      on_exit(fn -> File.rm(image) end)

      assert {:ok, converted} = Archiver.convert_file(image, unique_name())
      on_exit(fn -> File.rm(converted) end)

      assert Path.extname(converted) == ".webp"
      assert <<"RIFF", _size::binary-size(4), "WEBP", _rest::binary>> = File.read!(converted)
    end

    test "converts WAV audio to MP3" do
      audio = tmp_path("wav")
      File.write!(audio, silent_wav())
      on_exit(fn -> File.rm(audio) end)

      assert {:ok, converted} = Archiver.convert_file(audio, unique_name())
      on_exit(fn -> File.rm(converted) end)

      assert Path.extname(converted) == ".mp3"

      # an ID3 tag, or else straight into an MPEG layer III frame
      case File.read!(converted) do
        "ID3" <> _rest -> :ok
        <<0b11111111111::11, _version::2, 0b01::2, _rest::bitstring>> -> :ok
        other -> flunk("not an MP3: #{inspect(binary_slice(other, 0, 16))}")
      end
    end

    test "case insensitive file extensions" do
      # Test uppercase extensions
      temp_file = Path.join(System.tmp_dir(), "test_#{System.unique_integer()}.WEBP")
      File.write!(temp_file, "fake webp content")

      assert {:ok, ^temp_file} = Archiver.convert_file(temp_file, "output")

      File.rm(temp_file)
    end
  end

  describe "download_file/1" do
    test "streams the response body to a file with the URL's extension" do
      body = :crypto.strong_rand_bytes(200_000)
      url = serve(fn conn, _options -> Plug.Conn.send_resp(conn, 200, body) end)

      assert {:ok, filename} = Archiver.download_file(url <> "/output.png")
      on_exit(fn -> File.rm(filename) end)

      assert Path.extname(filename) == ".png"
      assert File.read!(filename) == body
    end

    test "returns an error and leaves no file behind on a non-success status" do
      url = serve(fn conn, _options -> Plug.Conn.send_resp(conn, 404, "not found") end)
      extension = ".missing#{System.unique_integer([:positive])}"

      assert {:error, {:unexpected_status, 404}} =
               Archiver.download_file(url <> "/output" <> extension)

      assert Path.wildcard(Path.join(System.tmp_dir(), "download_*" <> extension)) == []
    end

    test "handles invalid URLs" do
      assert_raise ArgumentError, fn ->
        Archiver.download_file("not-a-valid-url")
      end
    end
  end

  describe "archive_invocation/2" do
    setup do
      # a .webp needs no conversion, so these tests exercise download -> upload
      # without shelling out to ImageMagick
      url = "https://example.com/output.webp"

      Repatch.patch(Req, :get, fn ^url, opts ->
        stream = Keyword.fetch!(opts, :into)
        send(self(), {:download_path, stream.path})
        Enum.into(["fake webp content"], stream)
        {:ok, %{status: 200}}
      end)

      Repatch.patch(Archiver, :placeholder, fn _file_path -> nil end)

      %{invocation: %Invocation{id: 1, output: url}, next_invocation: %Invocation{id: 2}}
    end

    test "removes the downloaded file when the upload fails", ctx do
      Repatch.patch(Archiver, :upload_to_s3, fn _file_path -> {:error, :no_bucket} end)

      assert {:error, :upload_failed} =
               Archiver.archive_invocation(ctx.invocation, ctx.next_invocation)

      assert_received {:download_path, path}
      refute File.exists?(path)
    end

    test "removes the downloaded file when recording the archived URL fails", ctx do
      Repatch.patch(Archiver, :upload_to_s3, fn _file_path ->
        {:ok, "https://s3.example/out.webp"}
      end)

      Repatch.patch(Ash, :update!, fn _changeset, _opts -> raise "database is away" end)

      assert {:error, :update_failed} =
               Archiver.archive_invocation(ctx.invocation, ctx.next_invocation)

      assert_received {:download_path, path}
      refute File.exists?(path)
    end
  end

  describe "placeholder/1" do
    test "shrinks a WebP image to a data URI of a few hundred bytes" do
      image =
        Path.join(System.tmp_dir(), "placeholder_#{System.unique_integer([:positive])}.webp")

      {_, 0} = System.cmd("convert", ["-size", "1376x768", "plasma:", image])

      try do
        assert "data:image/webp;base64," <> encoded = Archiver.placeholder(image)
        assert <<"RIFF", _size::binary-size(4), "WEBP", _rest::binary>> = Base.decode64!(encoded)
        assert byte_size(encoded) < 1000
        refute File.exists?(Path.rootname(image) <> "-placeholder.webp")
      after
        File.rm(image)
      end
    end

    test "is nil for audio" do
      assert Archiver.placeholder("/tmp/output.mp3") == nil
    end
  end

  describe "upload_to_s3/1" do
    test "puts the file in the bucket with a signed request that browsers can cache for good" do
      stub_s3(200)
      file = tmp_path("webp")
      File.write!(file, "fake webp content")
      on_exit(fn -> File.rm(file) end)
      key = Path.basename(file)

      assert Archiver.upload_to_s3(file) ==
               {:ok, "https://fly.storage.tigris.dev/panic-invocation-outputs/#{key}"}

      assert_received {:s3_request, conn, "fake webp content"}
      assert conn.method == "PUT"
      assert conn.request_path == "/panic-invocation-outputs/#{key}"
      assert Plug.Conn.get_req_header(conn, "content-type") == ["image/webp"]

      assert Plug.Conn.get_req_header(conn, "cache-control") == [
               "public, max-age=31536000, immutable"
             ]

      assert ["AWS4-HMAC-SHA256 Credential=test-key-id/" <> signature] =
               Plug.Conn.get_req_header(conn, "authorization")

      assert signature =~ ~r"/s3/aws4_request,.*Signature=[0-9a-f]{64}$"
    end

    test "returns an error status from S3 as an error" do
      stub_s3(403)
      file = tmp_path("webp")
      File.write!(file, "fake webp content")
      on_exit(fn -> File.rm(file) end)

      assert {:error, "Upload failed with status 403" <> _detail} = Archiver.upload_to_s3(file)
    end

    test "returns error for non-existent file" do
      non_existent_file = "/tmp/does_not_exist_#{System.unique_integer()}"

      assert_raise File.Error, fn ->
        Archiver.upload_to_s3(non_existent_file)
      end
    end

    @tag :apikeys
    test "uploads and downloads text file successfully" do
      # Create a test text file
      test_content = "Hello, S3! This is a test file content.\nLine 2 of the test."
      temp_file = Path.join(System.tmp_dir(), "s3_test_#{System.unique_integer()}.txt")
      File.write!(temp_file, test_content)

      try do
        # Upload to S3
        case Archiver.upload_to_s3(temp_file) do
          {:ok, s3_url} ->
            # Download from S3 URL and verify content
            case Req.get(s3_url) do
              {:ok, %{status: 200, body: downloaded_content}} ->
                assert downloaded_content == test_content

              {:ok, %{status: status}} ->
                flunk("Download failed with status: #{status}")

              {:error, reason} ->
                flunk("Download failed: #{inspect(reason)}")
            end

          {:error, reason} ->
            flunk("Upload failed: #{inspect(reason)}")
        end
      after
        File.rm(temp_file)
      end
    end
  end

  defp unique_name, do: "archiver_test_#{System.unique_integer([:positive])}"

  defp tmp_path(extension), do: Path.join(System.tmp_dir(), "#{unique_name()}.#{extension}")

  # a tenth of a second of 16-bit mono silence at 8kHz
  defp silent_wav do
    samples = :binary.copy(<<0, 0>>, 800)

    <<"RIFF", 36 + byte_size(samples)::little-32, "WAVE", "fmt ", 16::little-32, 1::little-16, 1::little-16,
      8000::little-32, 16_000::little-32, 2::little-16, 16::little-16, "data", byte_size(samples)::little-32,
      samples::binary>>
  end

  defp serve(plug) do
    server = start_supervised!({Bandit, plug: plug, ip: :loopback, port: 0, startup_log: false})
    {:ok, {_address, port}} = ThousandIsland.listener_info(server)
    "http://localhost:#{port}"
  end

  # points ReqS3 at a local server, which answers with `status` and sends the
  # test each request and its body
  defp stub_s3(status) do
    test = self()

    url =
      serve(fn conn, _options ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(test, {:s3_request, conn, body})
        Plug.Conn.send_resp(conn, status, "")
      end)

    env = %{
      "AWS_ENDPOINT_URL_S3" => url,
      "AWS_ACCESS_KEY_ID" => "test-key-id",
      "AWS_SECRET_ACCESS_KEY" => "test-secret"
    }

    previous = Map.new(env, fn {name, _value} -> {name, System.get_env(name)} end)
    System.put_env(env)

    # a nil value unsets the variable
    on_exit(fn -> System.put_env(previous) end)
  end
end
