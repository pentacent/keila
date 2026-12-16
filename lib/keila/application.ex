defmodule Keila.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application
  require Keila
  @env Mix.env()

  def start(_type, _args) do
    maybe_run_migrations()

    children =
      [
        # Start the Ecto repository
        Keila.Repo,
        # Start the Telemetry supervisor
        KeilaWeb.Telemetry,
        # Start the PubSub system
        {Phoenix.PubSub, name: Keila.PubSub}
      ] ++
        cloud_specs() ++
        [
          # Start the Endpoint (http/https)
          KeilaWeb.Endpoint,
          # Liquid cache,
          Keila.Mailings.Renderer.LiquidCache,
          # Start Oban
          {Oban, oban_config()},
          # Keila Task Supervisor
          {Task.Supervisor, name: Keila.TaskSupervisor},
          # Keila Hashid Config cache
          %{
            id: Keila.Id.Cache,
            start: {Agent, :start_link, [&Keila.Id.hashid_config/0, [name: Keila.Id.Cache]]}
          }
        ] ++ scheduler_spec() ++ tz_updates_spec()

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Keila.Supervisor]

    Supervisor.start_link(children, opts)
    |> tap(fn _ ->
      maybe_fetch_updates()
    end)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  def config_change(changed, _new, removed) do
    KeilaWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp oban_config() do
    Application.get_env(:keila, Oban)
  end

  defp maybe_run_migrations() do
    unless Application.get_env(:keila, :skip_migrations) do
      Keila.ReleaseTasks.init()
    end
  end

  defp cloud_specs() do
    Keila.if_cloud do
      KeilaCloud.Application.child_specs()
    else
      []
    end
  end

  defp scheduler_spec() do
    if @env == :test do
      []
    else
      [{Keila.Mailings.Scheduler, []}]
    end
  end

  defp tz_updates_spec() do
    if @env == :test || @env == :dev || Application.get_env(:keila, :disable_tz_updates) do
      []
    else
      [{Tz.UpdatePeriodically, [interval_in_days: 7]}]
    end
  end

  defp maybe_fetch_updates() do
    unless @env == :test do
      :ok = Application.ensure_started(:oban)

      Keila.Instance.UpdateCronWorker.new(%{})
      |> Oban.insert()
    end
  end
end
