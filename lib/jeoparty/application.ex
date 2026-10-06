defmodule Jeoparty.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      JeopartyWeb.Telemetry,
      Jeoparty.Repo,
      {Oban, Application.fetch_env!(:jeoparty, Oban)},
      Jeoparty.Parties.BroadcastCoalescer,
      {DNSCluster, query: Application.get_env(:jeoparty, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Jeoparty.PubSub},
      # Start a worker by calling: Jeoparty.Worker.start_link(arg)
      # {Jeoparty.Worker, arg},
      # Start to serve requests, typically the last entry
      JeopartyWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Jeoparty.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    JeopartyWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
