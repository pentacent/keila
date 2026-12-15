require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeila.AccountSettings do
    use Ecto.Schema
    import Ecto.Changeset

    alias KeilaCloud.Mailings.SendWithKeila.Mx1.SubAccount

    @type t :: %__MODULE__{}

    embedded_schema do
      field :rate_limit_per_hour, :integer
      field :rate_limit_per_minute, :integer
      field :rate_limit_per_second, :integer
      field :mx1_sub_account_id, SubAccount.Id
    end

    def changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, [
        :rate_limit_per_hour,
        :rate_limit_per_minute,
        :rate_limit_per_second,
        :mx1_sub_account_id
      ])
    end
  end
end
