defmodule PanicWeb.AuthControllerTest do
  use PanicWeb.ConnCase, async: false
  use ExUnitProperties

  import PanicWeb.Helpers

  alias Panic.Fixtures

  describe "authentication flows" do
    test "user can sign in with valid credentials", %{conn: conn} do
      password = "password123"
      user = Fixtures.user(password)

      conn
      |> visit("/sign-in")
      |> fill_in("Email", with: user.email)
      |> fill_in("Password", with: password)
      |> submit()
      |> assert_has("a", text: "About")
    end

    test "signing in returns a visitor to the page that sent them to sign in", %{conn: conn} do
      password = "password123"
      user = Fixtures.user(password)

      conn
      |> visit("/installations")
      |> assert_path("/sign-in")
      |> fill_in("Email", with: user.email)
      |> fill_in("Password", with: password)
      |> submit()
      |> assert_path("/installations")
    end

    test "visitors can't register an account", %{conn: conn} do
      email = "stranger-#{System.unique_integer([:positive])}@example.com"

      params = %{
        "email" => email,
        "password" => "longenough1",
        "password_confirmation" => "longenough1"
      }

      post(conn, "/auth/user/password/register", %{"user" => params})

      assert {:error, _} = Ash.get(Panic.Accounts.User, %{email: email}, authorize?: false)
    end

    test "user sees error with invalid credentials", %{conn: conn} do
      password = "password123"
      user = Fixtures.user(password)

      conn
      |> visit("/sign-in")
      |> fill_in("Email", with: user.email)
      |> fill_in("Password", with: "wrong password")
      |> submit()
      |> assert_has("h1", text: "Authentication Error")
    end

    test "user can sign out", %{conn: conn} do
      %{conn: conn} = create_and_sign_in_user(%{conn: conn})

      conn
      |> visit("/networks")
      |> assert_has("h1", text: "Networks")

      conn = delete(conn, "/sign-out")
      assert redirected_to(conn) == "/"

      Phoenix.ConnTest.build_conn()
      |> visit("/networks")
      |> assert_has("button", text: "Sign in")
    end

    test "sign in redirects to originally requested page", %{conn: conn} do
      password = "password123"
      user = Fixtures.user(password)

      conn
      |> visit("/networks")
      |> assert_has("button", text: "Sign in")
      |> fill_in("Email", with: user.email)
      |> fill_in("Password", with: password)
      |> submit()
      |> then(fn session ->
        session |> visit("/networks") |> assert_has("h1", text: "Networks")
      end)
    end

    test "signing in through the form lasts until the user signs out", %{conn: conn} do
      password = "password123"
      user = Fixtures.user(password)

      conn
      |> visit("/sign-in")
      |> fill_in("Email", with: user.email)
      |> fill_in("Password", with: password)
      |> submit()
      |> visit("/installations")
      |> assert_has("#current-user-email", text: to_string(user.email))
      |> within("details", &click_link(&1, "Sign out"))
      |> visit("/installations")
      |> assert_path("/sign-in")
    end

    test "a wrong password leaves the visitor signed out", %{conn: conn} do
      user = Fixtures.user("password123")

      conn
      |> visit("/sign-in")
      |> fill_in("Email", with: user.email)
      |> fill_in("Password", with: "wrong password")
      |> submit()
      |> visit("/installations")
      |> assert_path("/sign-in")
    end

    test "password reset page renders", %{conn: conn} do
      token = Phoenix.Token.sign(PanicWeb.Endpoint, "reset_token", %{})

      visit(conn, ~p"/password-reset/#{token}")
    end

    test "anonymous user cannot access protected routes", %{conn: conn} do
      conn
      |> visit("/networks")
      |> assert_has("button", text: "Sign in")
    end

    test "authenticated user can access protected routes", %{conn: conn} do
      %{conn: conn} = create_and_sign_in_user(%{conn: conn})

      conn
      |> visit("/networks")
      |> assert_has("h1", text: "Networks")
    end

    test "sign in page is accessible when not authenticated", %{conn: conn} do
      conn
      |> visit("/sign-in")
      |> assert_has("button", text: "Sign in")
    end
  end
end
