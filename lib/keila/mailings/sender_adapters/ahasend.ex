defmodule Keila.Mailings.SenderAdapters.AhaSend do
  use Keila.Mailings.SenderAdapters.Adapter

  @impl true
  def name, do: "ahasend"

  @impl true
  def schema_fields do
    [
      ahasend_api_key: :string,
      ahasend_account_id: :string,
      ahasend_webhook_secret: :string
    ]
  end

  @impl true
  def changeset(changeset, params) do
    changeset
    |> cast(params, [:ahasend_api_key, :ahasend_account_id, :ahasend_webhook_secret])
    |> validate_required([:ahasend_api_key, :ahasend_account_id])
  end

  @impl true
  def to_swoosh_config(%{config: config}) do
    [
      adapter: Swoosh.Adapters.AhaSend,
      api_key: config.ahasend_api_key,
      account_id: config.ahasend_account_id
    ]
  end

  @impl true
  def put_provider_options(email, _sender) do
    Swoosh.Email.put_provider_option(email, :tracking, %{open: false, click: false})
  end

  @impl true
  def webhook_config(%{config: config}) do
    [secret: config.ahasend_webhook_secret]
  end

  @doc """
  Returns `true` if one of the given signatures is valid for the webhook ID,
  timestamp and raw request body of an AhaSend webhook request.
  """
  @spec valid_webhook_signature?(String.t(), String.t(), String.t(), String.t(), binary()) ::
          boolean()
  def valid_webhook_signature?(signatures, secret, webhook_id, timestamp, raw_body) do
    signed_content = "#{webhook_id}.#{timestamp}.#{raw_body}"

    expected_signature =
      "v1," <> Base.encode64(:crypto.mac(:hmac, :sha256, secret, signed_content))

    signatures
    |> String.split(" ")
    |> Enum.any?(&Plug.Crypto.secure_compare(&1, expected_signature))
  end
end
