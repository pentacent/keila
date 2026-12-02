defmodule Keila.Repo.Migrations.AddFormParamsEmailIpCancelledAt do
  use Ecto.Migration

  def change do
    alter table("contacts_form_params") do
      add :email, :citext
      add :ip, :inet
      add :cancelled_at, :utc_datetime
    end

    execute "UPDATE contacts_form_params SET email = params->>'email'", ""

    create index("contacts_form_params", [:email, :form_id])
  end
end
