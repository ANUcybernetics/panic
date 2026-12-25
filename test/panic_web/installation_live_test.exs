defmodule PanicWeb.InstallationLiveTest do
  @moduledoc """
  Managing installations and their watchers from the installation pages.
  """
  use PanicWeb.ConnCase, async: false

  alias Panic.Engine
  alias Panic.Watcher.Installation

  setup {PanicWeb.Helpers, :create_and_sign_in_user}

  test "the Vestaboard hold can be tuned on the installation page", %{conn: conn, user: user} do
    network = Engine.create_network!("Hold network", "for installation tests", actor: user)

    installation =
      Installation
      |> Ash.Changeset.for_create(:create, %{name: "Birch", network_id: network.id}, actor: user)
      |> Ash.create!()

    assert installation.vestaboard_hold_seconds == 10

    conn
    |> visit("/installations/#{installation.id}")
    |> assert_has("p", text: "Vestaboard hold: 10s")
    |> click_link("Edit installation")
    |> fill_in("Vestaboard hold (seconds)", with: "7")
    |> submit()
    |> assert_has("p", text: "Vestaboard hold: 7s")

    assert Ash.reload!(installation, authorize?: false).vestaboard_hold_seconds == 7
  end

  test "an installation can be created, renamed and deleted", %{conn: conn, user: user} do
    network = Engine.create_network!("Foyer network", "for installation tests", actor: user)

    session =
      conn
      |> visit("/installations")
      |> click_link("New installation")
      |> fill_in("Name", with: "Foyer")
      |> select("Network", option: "Foyer network")
      |> click_button("Save Installation")
      |> assert_has("#installations td", text: "Foyer")

    assert [installation] = Panic.Watcher.list_installations!(actor: user)
    assert installation.network_id == network.id

    session
    |> click_link("#installations-#{installation.id} a", "Edit")
    |> fill_in("Name", with: "Atrium")
    |> click_button("Save Installation")
    |> assert_has("#installations td", text: "Atrium")

    assert Ash.reload!(installation, authorize?: false).name == "Atrium"

    conn
    |> visit("/installations")
    |> within("#installations-#{installation.id}", &click_button(&1, "Delete"))
    |> refute_has("#installations td", text: "Atrium")

    assert Panic.Watcher.list_installations!(actor: user) == []
  end

  test "grid, single and Vestaboard watchers can be added and deleted", %{conn: conn, user: user} do
    installation = create_installation(user)

    conn
    |> visit("/installations/#{installation.id}")
    |> click_link("Add watcher")
    |> assert_has("#watcher-form label", text: "Rows")
    |> refute_has("#watcher-form label", text: "Stride")
    |> fill_in("Name", with: "wall")
    |> fill_in("Rows", with: "2")
    |> fill_in("Columns", with: "3")
    |> click_button("Add Watcher")
    |> assert_has("#watcher-wall", text: "2 × 3 grid")
    |> click_link("Add watcher")
    |> select("Type", option: "Single - Show one invocation at a time")
    |> refute_has("#watcher-form label", text: "Rows")
    |> assert_has("#watcher-form label", text: "Stride")
    |> refute_has("#watcher-form label", text: "Vestaboard Name")
    |> fill_in("Name", with: "spotlight")
    |> fill_in("Stride", with: "3")
    |> fill_in("Offset", with: "1")
    |> check("Show invoking state")
    |> click_button("Add Watcher")
    |> assert_has("#watcher-spotlight",
      text: "Shows every 3rd invocation, offset 1 (shows invoking)"
    )
    |> click_link("Add watcher")
    |> select("Type", option: "Vestaboard - Display for Vestaboard device")
    |> assert_has("#watcher-form label", text: "Stride")
    |> fill_in("Name", with: "board")
    |> fill_in("Stride", with: "2")
    |> fill_in("Offset", with: "0")
    |> select("Vestaboard Name", option: "Panic 2")
    |> check("Show initial prompt")
    |> click_button("Add Watcher")
    |> assert_has("#watcher-board", text: "Panic 2 - every 2nd, offset 0, shows initial prompt")
    |> within("#watcher-spotlight", &click_button(&1, "Delete"))
    |> refute_has("#watcher-spotlight")
    |> assert_has("#watcher-wall")

    assert [
             %{name: "wall", type: :grid, rows: 2, columns: 3},
             %{
               name: "board",
               type: :vestaboard,
               stride: 2,
               offset: 0,
               vestaboard_name: :panic_2,
               initial_prompt: true
             }
           ] = Ash.reload!(installation, authorize?: false).watchers
  end

  test "an invalid watcher shows an error and saves nothing", %{conn: conn, user: user} do
    installation = create_installation(user)

    conn
    |> visit("/installations/#{installation.id}/show/add_watcher")
    |> select("Type", option: "Single - Show one invocation at a time")
    |> fill_in("Name", with: "spotlight")
    |> fill_in("Stride", with: "2")
    |> fill_in("Offset", with: "2")
    |> click_button("Add Watcher")
    |> assert_has("#watcher-form", text: "offset must be less than stride")

    assert Ash.reload!(installation, authorize?: false).watchers == []
  end

  test "editing a watcher starts from its saved values", %{conn: conn, user: user} do
    installation =
      user
      |> create_installation()
      |> Panic.Watcher.add_watcher!(%{type: :single, name: "spotlight", stride: 3, offset: 1},
        actor: user
      )

    conn
    |> visit("/installations/#{installation.id}")
    |> within("#watcher-spotlight", &click_link(&1, "Edit"))
    |> assert_has("#watcher-form input[name$='[name]'][value='spotlight']")
    |> assert_has("#watcher-form input[name$='[stride]'][value='3']")
    |> assert_has("#watcher-form input[name$='[offset]'][value='1']")
    |> fill_in("Stride", with: "5")
    |> click_button("Update Watcher")
    |> assert_has("#watcher-spotlight", text: "Shows every 5th invocation, offset 1")

    assert [%{name: "spotlight", type: :single, stride: 5, offset: 1}] =
             Ash.reload!(installation, authorize?: false).watchers
  end

  test "another user's installation can't be opened", %{conn: conn} do
    installation = create_installation(Panic.Fixtures.user())

    conn |> visit("/installations") |> refute_has("#installations td", text: installation.name)

    for path <- ["", "/edit", "/show/add_watcher"] do
      assert_raise Ash.Error.Invalid, ~r/not found/, fn ->
        visit(conn, "/installations/#{installation.id}#{path}")
      end
    end
  end

  defp create_installation(user) do
    network = Engine.create_network!("Watcher network", "for installation tests", actor: user)
    Panic.Watcher.create_installation!(%{name: "Gallery", network_id: network.id}, actor: user)
  end
end
