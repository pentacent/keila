require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Migrations.AddSendWithKeilaMx1SubAccounts do
    use Ecto.Migration

    def change do
      create table("swk_mx1_sub_accounts") do
        add(:name, :string, null: false)
        add(:ahasend_account_id, :string, null: false)
        add(:api_key, :string, null: false)
        add(:api_key_id, :string, null: false)
        add(:webhook_secret, :string, null: false)
        add(:webhook_id, :string, null: false)
        add(:is_default, :boolean, null: false, default: false)

        timestamps()
      end

      create(unique_index("swk_mx1_sub_accounts", [:is_default], where: "is_default"))
    end
  end
end
