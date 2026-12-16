require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Application do
    @moduledoc """
    Child specs of Keila Cloud for the supervision tree of `Keila.Application`.
    """

    @spec child_specs() :: [Supervisor.child_spec() | Supervisor.module_spec()]
    def child_specs() do
      [
        KeilaCloud.Mailings.SendWithKeila.AccountSettingsCache
      ]
    end
  end
end
