defmodule PanicWeb.BackupTest do
  @moduledoc """
  PhoenixTest tests for the backup functionality.
  Tests both the UI interaction and the actual backup download.
  """
  use PanicWeb.ConnCase

  import PhoenixTest

  alias PanicWeb.Helpers

  describe "backup download from admin panel" do
    test "admin users can see the backup button", %{conn: conn} do
      # Create and sign in as admin user
      %{conn: conn, user: _admin} = Helpers.create_and_sign_in_admin_user(%{conn: conn})

      # Navigate to admin panel and verify backup button exists
      conn
      |> visit("/admin")
      |> assert_has(~s(a[href="/admin/backup"][download]), text: "Download backup")
    end

    @tag :capture_log
    test "backup endpoint returns 403 for non-admin users", %{conn: conn} do
      %{conn: conn, user: _user} = Helpers.create_and_sign_in_user(%{conn: conn})

      conn = get(conn, ~p"/admin/backup")
      assert json_response(conn, 403) == %{"error" => "Forbidden"}
    end

    test "unauthenticated users get 403 when accessing backup endpoint", %{conn: conn} do
      conn = get(conn, ~p"/admin/backup")
      assert json_response(conn, 403) == %{"error" => "Forbidden"}
    end
  end

  describe "admin panel access" do
    test "regular users are redirected home", %{conn: conn} do
      %{conn: conn, user: _user} = Helpers.create_and_sign_in_user(%{conn: conn})

      conn
      |> visit("/admin")
      |> assert_path("/")
      |> assert_has("#flash-error", text: "Only admins can access that page")
    end

    test "signed-out visitors are sent to sign in", %{conn: conn} do
      conn
      |> visit("/admin")
      |> assert_path("/sign-in")
    end

    test "admin users see full functionality in admin panel", %{conn: conn} do
      %{conn: conn, user: _admin} = Helpers.create_and_sign_in_admin_user(%{conn: conn})

      conn
      |> visit("/admin")
      |> assert_has("h1", text: "Admin panel")
      |> assert_has("button", text: "Stop all jobs")
      |> assert_has(~s(a[href="/admin/backup"][download]), text: "Download backup")
    end
  end
end

defmodule PanicWeb.BackupDownloadTest do
  @moduledoc """
  The download itself. `VACUUM INTO` can't run inside the transaction the SQL
  sandbox wraps a test in, so this calls the controller on an unsandboxed
  connection, which writes nothing to the database.
  """
  use ExUnit.Case, async: false

  import Phoenix.ConnTest
  import Plug.Conn

  alias Ecto.Adapters.SQL.Sandbox
  alias Exqlite.Sqlite3

  test "an admin downloads a copy of the database" do
    admin = %Panic.Accounts.User{admin: true}
    backups = Path.join(System.tmp_dir!(), "backup_*.db")
    before = Path.wildcard(backups)

    conn =
      Sandbox.unboxed_run(Panic.Repo, fn ->
        PanicWeb.BackupController.download(assign(build_conn(), :current_user, admin), %{})
      end)

    body = response(conn, 200)
    assert get_resp_header(conn, "content-type") == ["application/octet-stream; charset=utf-8"]
    assert [disposition] = get_resp_header(conn, "content-disposition")
    assert disposition =~ ~r/^attachment; filename="panic_backup_.+\.db"$/

    # nothing left behind on the server
    assert Path.wildcard(backups) == before

    copy = Path.join(System.tmp_dir!(), "downloaded_#{System.unique_integer([:positive])}.db")
    File.write!(copy, body)
    on_exit(fn -> File.rm(copy) end)

    {:ok, db} = Sqlite3.open(copy, mode: :readonly)
    {:ok, query} = Sqlite3.prepare(db, "SELECT name FROM sqlite_master WHERE type = 'table'")
    {:ok, tables} = Sqlite3.fetch_all(db, query)
    :ok = Sqlite3.release(db, query)
    :ok = Sqlite3.close(db)

    assert ["users"] in tables
    assert ["installations"] in tables
  end
end
