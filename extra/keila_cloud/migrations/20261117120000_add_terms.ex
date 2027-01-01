require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Migrations.AddTerms do
    use Ecto.Migration

    def change do
      create table("terms_versions") do
        add :date, :date, null: false
        add :required, :boolean, null: false, default: false
        add :acceptance_deadline, :date
        add :terms, :map, null: false
        add :dpa, :map, null: false
        add :tom, :map, null: false
        add :subprocessors, :map, null: false
        add :privacy_policy, :map, null: false

        timestamps()
      end

      create unique_index("terms_versions", [:date])
      create unique_index("terms_versions", [:required], where: "required")

      create table("terms_acceptances") do
        add :account_id, references("accounts", on_delete: :delete_all), null: false
        add :user_id, references("users", on_delete: :nilify_all)
        add :user_email, :string
        add :version, :date, null: false

        timestamps(updated_at: false)
      end

      create unique_index("terms_acceptances", [:account_id, :version])

      alter table("accounts") do
        add :accepted_terms_version, :date
      end

      execute(
        """
        UPDATE accounts SET accepted_terms_version =
          CASE
            WHEN inserted_at >= DATE '2026-12-20' THEN DATE '2026-12-19'
            ELSE inserted_at::date - 1
          END
        """,
        ""
      )

      execute(
        """
        INSERT INTO terms_acceptances (account_id, version, inserted_at)
        SELECT id, accepted_terms_version, now() FROM accounts
        """,
        ""
      )
    end
  end
end
