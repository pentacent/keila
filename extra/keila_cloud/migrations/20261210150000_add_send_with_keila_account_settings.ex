require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Migrations.AddSendWithKeilaAccountSettings do
    use Ecto.Migration

    def change do
      alter table("accounts") do
        add(:swk_settings, :jsonb)
      end
    end
  end
end
