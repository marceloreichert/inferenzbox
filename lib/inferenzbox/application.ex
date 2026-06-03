defmodule Inferenzbox.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      InferenzboxWeb.Telemetry,
      Inferenzbox.Repo,
      {DNSCluster, query: Application.get_env(:inferenzbox, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Inferenzbox.PubSub},
      # Start a worker by calling: Inferenzbox.Worker.start_link(arg)
      # {Inferenzbox.Worker, arg},
      # Start to serve requests, typically the last entry
      InferenzboxWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Inferenzbox.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    InferenzboxWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
