require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeila.Mx1.SubAccount do
    use Keila.Schema, prefix: "mx1sa"

    @creation_fields [:name, :ahasend_account_id, :is_default]

    schema "swk_mx1_sub_accounts" do
      field :name, :string
      field :ahasend_account_id, :string
      field :api_key, :string, redact: true
      field :api_key_id, :string
      field :webhook_secret, :string, redact: true
      field :webhook_id, :string
      field :is_default, :boolean, default: false

      timestamps()
    end

    @spec creation_changeset(t(), map()) :: Ecto.Changeset.t(t())
    def creation_changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, @creation_fields)
      |> validate_required([:name, :ahasend_account_id])
      |> unique_constraint(:is_default)
    end

    @spec api_key_changeset(t() | Ecto.Changeset.t(t()), map()) :: Ecto.Changeset.t(t())
    def api_key_changeset(struct_or_changeset, params) do
      struct_or_changeset
      |> cast(params, [:api_key, :api_key_id])
      |> validate_required([:api_key, :api_key_id])
    end

    @spec webhook_changeset(t() | Ecto.Changeset.t(t()), map()) :: Ecto.Changeset.t(t())
    def webhook_changeset(struct_or_changeset, params) do
      struct_or_changeset
      |> cast(params, [:webhook_secret, :webhook_id])
      |> validate_required([:webhook_secret, :webhook_id])
    end
  end
end
