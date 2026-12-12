require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeila.AccountSettingsCache do
    @moduledoc """
    Caches the Account ID and Send with Keila account settings for projects.
    """

    use GenServer

    require Logger

    alias Keila.Accounts
    alias Keila.Accounts.Account
    alias Keila.Projects.Project
    alias KeilaCloud.Mailings.SendWithKeila.AccountSettings

    @table __MODULE__
    @ttl :timer.minutes(5)

    def start_link(_opts) do
      GenServer.start_link(__MODULE__, nil, name: __MODULE__)
    end

    @doc """
    Returns the ID and the Send with Keila settings of the Account of the
    Project specified by `project_id`.

    Returns `nil` if the Project has no Account.
    """
    @spec get(Project.id()) :: {Account.id(), AccountSettings.t() | nil} | nil
    def get(project_id) do
      now = now()

      case :ets.lookup(@table, project_id) do
        [{^project_id, entry, expires_at}] when expires_at > now ->
          entry

        _ ->
          entry = fetch(project_id)
          :ets.insert(@table, {project_id, entry, now + @ttl})
          entry
      end
    end

    @doc """
    Removes all entries.
    """
    @spec clear() :: :ok
    def clear() do
      :ets.delete_all_objects(@table)
      :ok
    end

    defp fetch(project_id) do
      case Accounts.get_project_account(project_id) do
        nil ->
          Logger.warning("Send with Keila: no account found for project #{project_id}")
          nil

        account ->
          {account.id, account.swk_settings}
      end
    end

    @impl true
    def init(_) do
      table = :ets.new(@table, [:set, :public, :named_table, {:read_concurrency, true}])

      {:ok, table}
    end

    defp now() do
      System.monotonic_time(:millisecond)
    end
  end
end
