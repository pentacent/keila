require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Terms.Acceptance do
    use Keila.Schema, prefix: "ta"

    @creation_fields [:account_id, :user_id, :user_email, :version]

    schema "terms_acceptances" do
      field :version, :date
      field :user_email, :string

      belongs_to(:account, Keila.Accounts.Account, type: Keila.Accounts.Account.Id)
      belongs_to(:user, Keila.Auth.User, type: Keila.Auth.User.Id)

      timestamps(updated_at: false)
    end

    @spec creation_changeset(t(), Ecto.Changeset.data()) :: Ecto.Changeset.t(t())
    def creation_changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, @creation_fields)
      |> validate_required([:account_id, :version])
    end
  end
end
