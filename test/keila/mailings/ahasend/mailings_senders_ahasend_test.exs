defmodule Keila.Mailings.SendersAhaSendTest do
  use ExUnit.Case, async: true
  alias Keila.Mailings.SenderAdapters.AhaSend

  @webhook_secret "aha-whsec-test"
  @webhook_id "msg_test"
  @timestamp "1796723416"
  @raw_body ~s({"type": "message.bounced", "data": {}})

  describe "valid_webhook_signature?/5" do
    @describetag :mailings_ahasend

    test "returns true for a signature made with the webhook secret" do
      signature = sign(@webhook_secret)

      assert valid_webhook_signature?(signature)
    end

    test "returns true if one of several signatures is valid" do
      signatures = sign("aha-whsec-other") <> " " <> sign(@webhook_secret)

      assert valid_webhook_signature?(signatures)
    end

    test "returns false for a signature made with another secret" do
      signature = sign("aha-whsec-other")

      refute valid_webhook_signature?(signature)
    end
  end

  defp valid_webhook_signature?(signatures) do
    AhaSend.valid_webhook_signature?(
      signatures,
      @webhook_secret,
      @webhook_id,
      @timestamp,
      @raw_body
    )
  end

  defp sign(secret) do
    signed_content = "#{@webhook_id}.#{@timestamp}.#{@raw_body}"

    "v1," <> Base.encode64(:crypto.mac(:hmac, :sha256, secret, signed_content))
  end
end
