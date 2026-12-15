require Keila

Keila.if_cloud do
  defmodule KeilaWeb.CloudAhaSendWebhookControllerTest do
    use KeilaWeb.ConnCase, async: false
    alias KeilaCloud.Mailings.SendWithKeila
    alias KeilaCloud.Mailings.SendWithKeila.Mx1.SubAccount

    @webhook_secret "aha-whsec-test"
    @receipt "00000000-aaaa-bbbb-cccc-000000000001"

    setup do
      user = insert!(:user)
      account = insert!(:account)
      :ok = Keila.Accounts.set_user_account(user.id, account.id)
      {:ok, project} = Keila.Projects.create_project(user.id, params(:project))

      sub_account =
        Keila.Repo.insert!(%SubAccount{
          name: "pilot",
          ahasend_account_id: "00000000-aaaa-bbbb-cccc-000000000002",
          api_key: "aha-sk-test",
          api_key_id: "00000000-aaaa-bbbb-cccc-000000000004",
          webhook_secret: @webhook_secret,
          webhook_id: "00000000-aaaa-bbbb-cccc-000000000003"
        })

      {:ok, _account} =
        SendWithKeila.update_account_settings(account.id, %{mx1_sub_account_id: sub_account.id})

      now = DateTime.utc_now(:second)

      sender =
        insert!(:mailings_sender,
          project: project,
          from_email: "peter@example.com",
          verified_from_email: "peter@example.com",
          config: %{
            type: "send_with_keila",
            swk_domain: "example.com",
            swk_domain_verified_at: now,
            swk_mx1_set_up_at: now,
            swk_mx1_sub_account_id: sub_account.id
          }
        )

      contact = insert!(:contact, project_id: project.id)

      message =
        insert!(:message,
          project: project,
          sender_id: sender.id,
          contact_id: contact.id,
          receipt: @receipt
        )

      %{message: message}
    end

    @tag :ahasend_webhook_controller
    test "handles bounces for Send with Keila senders", %{conn: conn, message: message} do
      conn = post_webhook(conn, @webhook_secret)

      assert 200 == conn.status
      assert %{status: :unreachable} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
    end

    defp post_webhook(conn, secret) do
      body =
        Jason.encode!(%{
          "type" => "message.bounced",
          "webhook_id" => "00000000-aaaa-bbbb-cccc-000000000003",
          "timestamp" => "2026-12-03T09:50:16.687031577Z",
          "data" => %{
            "account_id" => "00000000-aaaa-bbbb-cccc-000000000002",
            "event" => "on_bounced",
            "from" => "peter@example.com",
            "recipient" => "lois@example.com",
            "subject" => "Hello Lois",
            "message_id_header" => "<test@example.com>",
            "id" => @receipt,
            "delivery_attempt" => %{"classification" => "InvalidRecipient", "smtp_code" => 550}
          }
        })

      webhook_id = "msg_test"
      timestamp = to_string(System.os_time(:second))
      signed_content = "#{webhook_id}.#{timestamp}.#{body}"
      signature = Base.encode64(:crypto.mac(:hmac, :sha256, secret, signed_content))

      conn
      |> put_req_header("content-type", "application/json")
      |> put_req_header("webhook-id", webhook_id)
      |> put_req_header("webhook-timestamp", timestamp)
      |> put_req_header("webhook-signature", "v1," <> signature)
      |> post(Routes.ahasend_webhook_path(conn, :webhook), body)
    end
  end
end
