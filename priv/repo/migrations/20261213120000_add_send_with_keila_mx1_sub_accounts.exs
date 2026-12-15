defmodule Keila.Repo.Migrations.AddSendWithKeilaMx1SubAccounts do
  use Ecto.Migration
  require Keila

  Keila.if_cloud do
    Code.ensure_loaded!(KeilaCloud.Migrations.AddSendWithKeilaMx1SubAccounts)
    defdelegate change(), to: KeilaCloud.Migrations.AddSendWithKeilaMx1SubAccounts
  else
    def change do
      :ok
    end
  end
end
