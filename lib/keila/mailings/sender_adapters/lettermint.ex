defmodule Keila.Mailings.SenderAdapters.Lettermint do
  use Keila.Mailings.SenderAdapters.Adapter

  @impl true
  def name, do: "lettermint"

  @impl true
  def schema_fields do
    [
      lettermint_api_token: :string
    ]
  end

  @impl true
  def changeset(changeset, params) do
    changeset
    |> cast(params, [:lettermint_api_token])
    |> validate_required([:lettermint_api_token])
  end

  @impl true
  def to_swoosh_config(%{config: config}) do
    [
      adapter: Swoosh.Adapters.Lettermint,
      api_token: config.lettermint_api_token
    ]
  end
end
