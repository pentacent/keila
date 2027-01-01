require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Terms.DocumentUrls do
    @moduledoc """
    The English and German URLs of a legal document.
    """

    use Ecto.Schema
    import Ecto.Changeset

    @type t :: %__MODULE__{en: String.t(), de: String.t()}

    @primary_key false
    embedded_schema do
      field :en, :string
      field :de, :string
    end

    @spec changeset(t(), Ecto.Changeset.data()) :: Ecto.Changeset.t(t())
    def changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, [:en, :de])
      |> validate_required([:en, :de])
    end
  end
end
