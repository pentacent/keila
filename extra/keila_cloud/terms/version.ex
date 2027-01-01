require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Terms.Version do
    @moduledoc """
    A version of the Terms of Service, identified by its date.

    Each version links the Terms of Service, the Data Processing Agreement,
    its technical and organizational measures (TOM), its list of
    subprocessors and the privacy policy.
    """

    use Keila.Schema, prefix: "tv"

    alias KeilaCloud.Terms.DocumentUrls

    @creation_fields [:date, :required, :acceptance_deadline]

    schema "terms_versions" do
      field :date, :date
      field :required, :boolean, default: false
      field :acceptance_deadline, :date

      embeds_one :terms, DocumentUrls
      embeds_one :dpa, DocumentUrls
      embeds_one :tom, DocumentUrls
      embeds_one :subprocessors, DocumentUrls
      embeds_one :privacy_policy, DocumentUrls

      timestamps()
    end

    @spec creation_changeset(t(), Ecto.Changeset.data()) :: Ecto.Changeset.t(t())
    def creation_changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, @creation_fields)
      |> validate_required([:date])
      |> cast_embed(:terms, required: true)
      |> cast_embed(:dpa, required: true)
      |> cast_embed(:tom, required: true)
      |> cast_embed(:subprocessors, required: true)
      |> cast_embed(:privacy_policy, required: true)
      |> unique_constraint(:date)
      |> unique_constraint(:required)
    end
  end
end
