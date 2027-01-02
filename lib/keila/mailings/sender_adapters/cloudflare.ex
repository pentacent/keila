defmodule Keila.Mailings.SenderAdapters.Cloudflare do
  @moduledoc """
  Sends campaigns through the Cloudflare Email Service REST API using
  `Swoosh.Adapters.Cloudflare`.

  The API token needs the `Email Sending: Edit` permission and the account ID is
  the Cloudflare account that owns the onboarded sending domain. The sender
  `from` address must be on a domain onboarded for Email Sending.
  """

  use Keila.Mailings.SenderAdapters.Adapter

  require Logger

  @allowed_precedence_values ~w(bulk list junk)

  # Match Swoosh.Adapters.Cloudflare.validate_config/1 so invalid credentials
  # fail in the form instead of raising at delivery time.
  @account_id_regex ~r/\A[a-zA-Z0-9_-]+\z/
  @api_token_regex ~r/\A[!-~]+\z/

  @impl true
  def name, do: "cloudflare"

  @impl true
  def schema_fields do
    [
      cloudflare_account_id: :string,
      cloudflare_api_token: :string
    ]
  end

  @impl true
  def changeset(changeset, params) do
    changeset
    |> cast(params, [:cloudflare_account_id, :cloudflare_api_token])
    |> update_change(:cloudflare_account_id, &trim_if_binary/1)
    |> update_change(:cloudflare_api_token, &trim_if_binary/1)
    |> validate_required([:cloudflare_account_id, :cloudflare_api_token])
    |> validate_format(:cloudflare_account_id, @account_id_regex)
    |> validate_format(:cloudflare_api_token, @api_token_regex)
  end

  @impl true
  def to_swoosh_config(%{config: config}) do
    [
      adapter: Swoosh.Adapters.Cloudflare,
      account_id: config.cloudflare_account_id,
      api_token: config.cloudflare_api_token
    ]
  end

  @impl true
  def put_provider_options(%Swoosh.Email{headers: headers} = email, _sender) do
    %{email | headers: sanitize_headers(headers)}
  end

  defp trim_if_binary(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp trim_if_binary(value), do: value

  # Normalize only the headers Keila itself generates that Cloudflare otherwise
  # rejects outright (https://developers.cloudflare.com/email-service/reference/headers/).
  defp sanitize_headers(headers) do
    {kept, dropped_unsubscribe?} =
      Enum.reduce(headers, {%{}, false}, fn {name, value}, {acc, dropped?} ->
        case String.downcase(name) do
          "precedence" ->
            {put_sanitized_precedence(acc, name, value), dropped?}

          "list-unsubscribe" ->
            if Regex.match?(~r/<http:\/\//i, value) do
              Logger.warning(
                "Cloudflare sender: dropping #{name} header with non-HTTPS URI (set URL_SCHEMA=https to enable)"
              )

              {acc, true}
            else
              {Map.put(acc, name, value), dropped?}
            end

          _ ->
            {Map.put(acc, name, value), dropped?}
        end
      end)

    if dropped_unsubscribe? do
      drop_unsubscribe_post(kept)
    else
      kept
    end
  end

  # Cloudflare accepts only lowercase `bulk`, `list`, or `junk` for Precedence,
  # while Keila sets `Precedence: Bulk` on campaign messages by default.
  defp put_sanitized_precedence(acc, name, value) do
    normalized = String.downcase(value)

    if normalized in @allowed_precedence_values do
      Map.put(acc, name, normalized)
    else
      Logger.warning(
        "Cloudflare sender: dropping Precedence header with unsupported value #{inspect(value)}"
      )

      acc
    end
  end

  # Cloudflare rejects List-Unsubscribe-Post when List-Unsubscribe is absent or
  # lacks an HTTPS URI.
  defp drop_unsubscribe_post(headers) do
    Enum.reduce(headers, %{}, fn {name, value}, acc ->
      if String.downcase(name) == "list-unsubscribe-post" do
        Logger.warning(
          "Cloudflare sender: dropping #{name} header because List-Unsubscribe was dropped"
        )

        acc
      else
        Map.put(acc, name, value)
      end
    end)
  end
end
