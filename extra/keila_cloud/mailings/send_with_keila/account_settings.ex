require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeila.AccountSettings do
    use Ecto.Schema
    import Ecto.Changeset

    @type t :: %__MODULE__{}

    embedded_schema do
      field :rate_limit_per_hour, :integer
      field :rate_limit_per_minute, :integer
      field :rate_limit_per_second, :integer
    end

    def changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, [:rate_limit_per_hour, :rate_limit_per_minute, :rate_limit_per_second])
    end
  end
end
