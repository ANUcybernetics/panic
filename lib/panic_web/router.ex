defmodule PanicWeb.Router do
  use PanicWeb, :router
  use AshAuthentication.Phoenix.Router

  import PanicWeb.ApiAuth, only: [reject_blank_bearer: 2, require_admin: 2]

  alias Panic.Accounts.User

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {PanicWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :load_from_session
    plug :store_return_to
  end

  @no_return_to ~w(/sign-in /sign-out /auth /admin/backup)

  # `AuthController.success/4` sends a new sign-in to the session's
  # `:return_to`. A LiveView's `on_mount` can't write the session, so the page a
  # signed-out visitor asked for is recorded here, before `LiveUserAuth` sends
  # them to sign in.
  defp store_return_to(%{method: "GET"} = conn, _opts) do
    if conn.assigns[:current_user] ||
         Enum.any?(@no_return_to, &String.starts_with?(conn.request_path, &1)) do
      conn
    else
      put_session(conn, :return_to, current_path(conn))
    end
  end

  defp store_return_to(conn, _opts), do: conn

  pipeline :api do
    plug :accepts, ["json"]
    plug :reject_blank_bearer

    plug AshAuthentication.Strategy.ApiKey.Plug,
      resource: User,
      required?: false,
      on_error: &PanicWeb.ApiAuth.unauthorized/2

    plug :require_admin
  end

  scope "/api" do
    forward "/swaggerui", OpenApiSpex.Plug.SwaggerUI,
      path: "/api/open_api",
      default_model_expand_depth: 4
  end

  scope "/api" do
    pipe_through :api

    forward "/", PanicWeb.AshJsonApiRouter
  end

  scope "/", PanicWeb do
    pipe_through :browser

    sign_in_route(
      overrides: [PanicWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.DaisyUI],
      auth_routes_prefix: "/auth"
    )

    sign_out_route AuthController
    auth_routes AuthController, User

    # Routes that don't need WatcherSubscriber
    ash_authentication_live_session :authentication_required,
      on_mount: [{PanicWeb.LiveUserAuth, :live_user_required}] do
      scope "/installations" do
        live "/", InstallationLive.Index, :index
        live "/new", InstallationLive.Index, :new
        live "/:id/edit", InstallationLive.Index, :edit

        live "/:id", InstallationLive.Show, :show
        live "/:id/show/edit", InstallationLive.Show, :edit
        live "/:id/show/add_watcher", InstallationLive.Show, :add_watcher
        live "/:id/show/edit_watcher/:name", InstallationLive.Show, :edit_watcher
      end
    end

    ash_authentication_live_session :admin_required,
      on_mount: [{PanicWeb.LiveUserAuth, :live_admin_required}] do
      live "/admin", AdminLive, :index
    end

    # Database backup endpoint (checks for an admin itself)
    get "/admin/backup", BackupController, :download

    # the old per-user pages, now /networks (the list) and /admin (the users)
    get "/users/*path", RedirectController, :networks

    # Routes that need WatcherSubscriber (authenticated)
    ash_authentication_live_session :authentication_required_with_watcher,
      on_mount: [
        {PanicWeb.LiveUserAuth, :live_user_required},
        PanicWeb.WatcherSubscriber
      ] do
      scope "/networks" do
        live "/", NetworkLive.Index, :index
        live "/new", NetworkLive.Index, :new
        live "/:network_id", NetworkLive.Show, :show
        live "/:network_id/edit", NetworkLive.Show, :edit
        live "/:network_id/info/qr", NetworkLive.Info, :qr
      end
    end

    # Routes that don't need WatcherSubscriber
    ash_authentication_live_session :authentication_optional,
      on_mount: [{PanicWeb.LiveUserAuth, :live_user_optional}] do
      live "/", IndexLive, :index

      # a helper for when you have to type URLs using a TV remote :/
      live "/r/:redirect", RedirectLive, :index

      # public, so a link from an anonymous terminal outlives its token
      live "/networks/:network_id/runs/:run_number", NetworkLive.RunImages, :images
    end

    # Routes that need WatcherSubscriber (optional auth)
    ash_authentication_live_session :authentication_optional_with_watcher,
      on_mount: [
        {PanicWeb.LiveUserAuth, :live_user_optional},
        PanicWeb.WatcherSubscriber
      ] do
      scope "/networks" do
        live "/:network_id/info", NetworkLive.Info, :info
        live "/:network_id/terminal", NetworkLive.Terminal, :terminal
        live "/:network_id/terminal/expired", NetworkLive.TerminalExpired, :expired
      end

      # static invocation display doesn't need a network ID
      live "/display/static/:invocation_id", NetworkLive.StaticDisplay, :single

      # Installation watcher routes
      live "/i/:id/:watcher_name", InstallationLive.WatcherDisplay, :display
    end

    # "static" pages (still liveviews, though)
    live "/about", AboutLive, :index
    live "/about/energy", AboutEnergyLive, :index
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:panic, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: PanicWeb.Telemetry
    end
  end

  # Catch-all route for 404 errors
  scope "/", PanicWeb do
    pipe_through :browser
    live "/*path", ErrorLive.NotFound, :not_found
  end
end
