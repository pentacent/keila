require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Billing.Plan do
    use Ecto.Schema
    import Ecto.Changeset

    @type t :: %__MODULE__{}

    embedded_schema do
      field :paddle_id, :string
      field :name, :string
      field :monthly_credits, :integer
      field :billing_interval, Ecto.Enum, values: [:month, :year]
      field :active?, :boolean, virtual: true
      field :promoted?, :boolean, virtual: true, default: true
    end

    @cast_fields ~w[paddle_id name monthly_credits billing_interval]a

    def new(paddle_id, name, monthly_credits, billing_interval, active?) do
      %__MODULE__{
        paddle_id: paddle_id,
        name: name,
        monthly_credits: monthly_credits,
        billing_interval: billing_interval,
        active?: active?
      }
    end

    def changeset(struct \\ %__MODULE__{}, params) do
      struct
      |> cast(params, @cast_fields)
      |> validate_required(@cast_fields)
      |> validate_number(:monthly_credits, greater_than: 0)
    end
  end
end
