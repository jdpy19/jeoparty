defmodule JeopartyWeb.Router do
  use JeopartyWeb, :router

  import JeopartyWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {JeopartyWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # Other scopes may use custom stacks.
  # scope "/api", JeopartyWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:jeoparty, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: JeopartyWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", JeopartyWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{JeopartyWeb.UserAuth, :require_authenticated}] do
      live "/", PartyLive.Index, :index
      live "/party", PartyLive.Index, :index
      live "/party/:code/join", PartyLive.Join, :join
      live "/party/:code", PartyLive.Show, :show
      live "/party/:code/settings", PartyLive.Settings, :edit
      live "/party/:code/settings/categories", PartyLive.CategoryProposalsLive, :index
      live "/party/:code/game", PartyLive.Game, :game
      live "/party/:code/categories/new", PartyLive.CategoryProposalLive, :new
      live "/party/:code/game/remote", PartyLive.Game, :remote
      live "/party/:code/tv", PartyLive.TV, :display
      live "/decks", DeckLive.Index, :index
      live "/decks/new", DeckLive.Edit, :new
      live "/decks/:id", DeckLive.Edit, :edit
      live "/users/settings", UserLive.Settings, :edit
      live "/users/setup", UserLive.Onboarding, :setup
    end
  end

  scope "/", JeopartyWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{JeopartyWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Login, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
