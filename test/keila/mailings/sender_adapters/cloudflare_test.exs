defmodule Keila.Mailings.SenderAdapters.CloudflareTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Keila.Mailings.Sender.Config
  alias Keila.Mailings.SenderAdapters.Cloudflare

  defp changeset(params) do
    Ecto.Changeset.change(%Config{type: "cloudflare"})
    |> Cloudflare.changeset(params)
  end

  defp errors_for(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, _opts} -> msg end)
  end

  test "requires and trims account ID and API token, matching Swoosh config validation" do
    refute changeset(%{}).valid?
    refute changeset(%{"cloudflare_account_id" => "account-123"}).valid?
    refute changeset(%{"cloudflare_api_token" => "token"}).valid?

    blank =
      changeset(%{
        "cloudflare_account_id" => "   ",
        "cloudflare_api_token" => "\t\n"
      })

    refute blank.valid?

    assert errors_for(blank) == %{
             cloudflare_account_id: ["can't be blank"],
             cloudflare_api_token: ["can't be blank"]
           }

    refute changeset(%{"cloudflare_account_id" => "bad/id", "cloudflare_api_token" => "tok"}).valid?

    refute changeset(%{"cloudflare_account_id" => "account-123", "cloudflare_api_token" => "a b"}).valid?

    valid =
      changeset(%{
        "cloudflare_account_id" => " account-123 ",
        "cloudflare_api_token" => " token-456\n"
      })

    assert valid.valid?
    assert Ecto.Changeset.get_change(valid, :cloudflare_account_id) == "account-123"
    assert Ecto.Changeset.get_change(valid, :cloudflare_api_token) == "token-456"
  end

  test "builds a valid Swoosh.Adapters.Cloudflare config" do
    config = %Config{
      type: "cloudflare",
      cloudflare_account_id: "account-123",
      cloudflare_api_token: "token-456"
    }

    swoosh_config = Cloudflare.to_swoosh_config(%{config: config})

    assert swoosh_config == [
             adapter: Swoosh.Adapters.Cloudflare,
             account_id: "account-123",
             api_token: "token-456"
           ]

    assert :ok == Swoosh.Adapters.Cloudflare.validate_config(swoosh_config)
  end

  test "lowercases Precedence and passes other headers through untouched" do
    email =
      Swoosh.Email.new()
      |> Swoosh.Email.header("List-Unsubscribe", "<https://keila.example/unsubscribe/abc>")
      |> Swoosh.Email.header("List-Unsubscribe-Post", "List-Unsubscribe=One-Click")
      |> Swoosh.Email.header("Precedence", "Bulk")
      |> Swoosh.Email.header("X-Keila-Invite", "1")
      |> Swoosh.Email.header("List-Id", "<news.example>")

    assert Cloudflare.put_provider_options(email, %{}).headers == %{
             "List-Unsubscribe" => "<https://keila.example/unsubscribe/abc>",
             "List-Unsubscribe-Post" => "List-Unsubscribe=One-Click",
             "Precedence" => "bulk",
             "X-Keila-Invite" => "1",
             "List-Id" => "<news.example>"
           }
  end

  test "drops unsupported Precedence values with a warning" do
    email = Swoosh.Email.new() |> Swoosh.Email.header("Precedence", "first-class")

    {sanitized, log} =
      with_log(fn ->
        Cloudflare.put_provider_options(email, %{})
      end)

    assert sanitized.headers == %{}
    assert log =~ "dropping Precedence header"
  end

  test "drops non-HTTPS List-Unsubscribe and any paired List-Unsubscribe-Post" do
    plain_http =
      Swoosh.Email.new()
      |> Swoosh.Email.header("List-Unsubscribe", "<http://keila.example/unsubscribe/abc>")

    {sanitized, log} =
      with_log(fn ->
        Cloudflare.put_provider_options(plain_http, %{})
      end)

    assert sanitized.headers == %{}
    assert log =~ "dropping List-Unsubscribe header with non-HTTPS URI"
    refute log =~ "List-Unsubscribe-Post"

    mixed_with_post =
      Swoosh.Email.new()
      |> Swoosh.Email.header(
        "List-Unsubscribe",
        "<https://keila.example/unsubscribe/abc>, <http://keila.example/unsubscribe/abc>"
      )
      |> Swoosh.Email.header("List-Unsubscribe-Post", "List-Unsubscribe=One-Click")
      |> Swoosh.Email.header("X-Keila-Invite", "1")

    {mixed_sanitized, mixed_log} =
      with_log(fn ->
        Cloudflare.put_provider_options(mixed_with_post, %{})
      end)

    assert mixed_sanitized.headers == %{"X-Keila-Invite" => "1"}
    assert mixed_log =~ "dropping List-Unsubscribe header with non-HTTPS URI"
    assert mixed_log =~ "dropping List-Unsubscribe-Post header"
  end
end
