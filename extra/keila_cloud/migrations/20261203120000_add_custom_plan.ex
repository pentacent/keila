require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Migrations.AddCustomPlan do
    use Ecto.Migration

    def change do
      alter table("accounts") do
        add(:custom_plan, :jsonb)
      end
    end
  end
end
