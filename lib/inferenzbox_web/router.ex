defmodule InferenzboxWeb.Router do
  use InferenzboxWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {InferenzboxWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", InferenzboxWeb do
    pipe_through :browser

    get "/", PageController, :home

    live "/market", MarketLive.Index, :index
    live "/scanner", ScannerLive.Index, :index
    live "/setups", SetupLive.Index, :index
    live "/setups/new", SetupLive.Form, :new
    live "/setups/:id/edit", SetupLive.Form, :edit
    live "/setups/:id/rules", SetupLive.Index, :rules

    live "/muzero", MuzeroLive.Index, :index
  end

  # Other scopes may use custom stacks.
  # scope "/api", InferenzboxWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:inferenzbox, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: InferenzboxWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
