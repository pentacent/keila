defmodule Keila.Repo.Migrations.AddCustomPlan do
  use Ecto.Migration
  require Keila

  Keila.if_cloud do
    Code.ensure_loaded!(KeilaCloud.Migrations.AddCustomPlan)
    defdelegate change(), to: KeilaCloud.Migrations.AddCustomPlan
  else
    def change do
      :ok
    end
  end
end
