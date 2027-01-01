defmodule Keila.Repo.Migrations.AddTerms do
  use Ecto.Migration
  require Keila

  Keila.if_cloud do
    Code.ensure_loaded!(KeilaCloud.Migrations.AddTerms)
    defdelegate change(), to: KeilaCloud.Migrations.AddTerms
  else
    def change do
      :ok
    end
  end
end
