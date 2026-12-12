defmodule Keila.Repo.Migrations.AddSendWithKeilaAccountSettings do
  use Ecto.Migration
  require Keila

  Keila.if_cloud do
    Code.ensure_loaded!(KeilaCloud.Migrations.AddSendWithKeilaAccountSettings)
    defdelegate change(), to: KeilaCloud.Migrations.AddSendWithKeilaAccountSettings
  else
    def change do
      :ok
    end
  end
end
