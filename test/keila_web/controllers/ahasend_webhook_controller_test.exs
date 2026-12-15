defmodule KeilaWeb.AhaSendWebhookControllerTest do
  use KeilaWeb.ConnCase, async: true

  @webhook_secret "aha-whsec-test"
  @receipt "00000000-aaaa-bbbb-cccc-000000000001"

  setup do
    _root = insert!(:group)
    user = insert!(:user)
    {:ok, project} = Keila.Projects.create_project(user.id, params(:project))

    sender =
      insert!(:mailings_sender,
        project: project,
        from_email: "peter@example.com",
        config: %{
          type: "ahasend",
          ahasend_api_key: "aha-sk-test",
          ahasend_account_id: "00000000-aaaa-bbbb-cccc-000000000002",
          ahasend_webhook_secret: @webhook_secret
        }
      )

    contact = insert!(:contact, project_id: project.id, email: "lois@example.com")

    message =
      insert!(:message,
        project: project,
        sender_id: sender.id,
        contact_id: contact.id,
        receipt: @receipt,
        sent_at: DateTime.utc_now(:second)
      )

    %{message: message}
  end

  @tag :ahasend_webhook_controller
  test "handles bounces from AhaSend", %{conn: conn, message: message} do
    delivery_attempt = %{
      "classification" => "InvalidRecipient",
      "smtp_code" => 550,
      "enhanced_status_code" => "5.1.1",
      "response" => "The email account that you tried to reach does not exist",
      "command" => "RCPT TO"
    }

    conn =
      post_message_webhook(conn, "message.bounced", %{"delivery_attempt" => delivery_attempt})

    assert 200 == conn.status
    assert %{status: :unreachable} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
  end

  @tag :ahasend_webhook_controller
  test "handles bounces for policy reasons as soft bounces", %{conn: conn, message: message} do
    delivery_attempt = %{"classification" => "PolicyRelated", "smtp_code" => 550}

    conn =
      post_message_webhook(conn, "message.bounced", %{"delivery_attempt" => delivery_attempt})

    assert 200 == conn.status
    assert %{soft_bounce_received_at: %DateTime{}} = Keila.Repo.reload(message)
    assert %{status: :active} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
  end

  @tag :ahasend_webhook_controller
  test "handles uncategorized bounces with a permanent SMTP code as hard bounces", %{
    conn: conn,
    message: message
  } do
    delivery_attempt = %{
      "classification" => "Uncategorized",
      "smtp_code" => 550,
      "enhanced_status_code" => "5.1.1"
    }

    conn =
      post_message_webhook(conn, "message.bounced", %{"delivery_attempt" => delivery_attempt})

    assert 200 == conn.status
    assert %{status: :unreachable} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
  end

  @tag :ahasend_webhook_controller
  test "handles bounces with a temporary SMTP code as soft bounces", %{
    conn: conn,
    message: message
  } do
    delivery_attempt = %{"smtp_code" => 452, "enhanced_status_code" => "4.2.2"}

    conn =
      post_message_webhook(conn, "message.bounced", %{"delivery_attempt" => delivery_attempt})

    assert 200 == conn.status
    assert %{soft_bounce_received_at: %DateTime{}} = Keila.Repo.reload(message)
    assert %{status: :active} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
  end

  @tag :ahasend_webhook_controller
  test "handles suppressions for complaints as complaints", %{conn: conn, message: message} do
    conn = post_complaint_webhook(conn)

    assert 200 == conn.status
    assert %{complaint_received_at: %DateTime{}} = Keila.Repo.reload(message)
    assert %{status: :unsubscribed} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
  end

  @tag :ahasend_webhook_controller
  test "handles complaints for the sender with the matching webhook secret",
       %{conn: conn, message: message1} do
    sender2 =
      insert!(:mailings_sender,
        project_id: message1.project_id,
        from_email: "brian@example.com",
        config: %{
          type: "ahasend",
          ahasend_api_key: "aha-sk-test",
          ahasend_account_id: "00000000-aaaa-bbbb-cccc-000000000004",
          ahasend_webhook_secret: "aha-whsec-other"
        }
      )

    message2 =
      insert!(:message,
        project_id: message1.project_id,
        sender_id: sender2.id,
        contact_id: message1.contact_id,
        sent_at: DateTime.add(message1.sent_at, -1, :hour)
      )

    conn = post_complaint_webhook(conn, "aha-whsec-other")

    assert 200 == conn.status
    assert %{complaint_received_at: %DateTime{}} = Keila.Repo.reload(message2)
  end

  @tag :ahasend_webhook_controller
  test "handles failed deliveries from AhaSend as soft bounces", %{conn: conn, message: message} do
    conn = post_message_webhook(conn, "message.failed")

    assert 200 == conn.status
    assert %{soft_bounce_received_at: %DateTime{}} = Keila.Repo.reload(message)
  end

  @tag :ahasend_webhook_controller
  test "ignores requests signed with another secret", %{conn: conn, message: message} do
    conn = post_message_webhook(conn, "message.bounced", %{}, "aha-whsec-other")

    assert 200 == conn.status
    assert %{status: :active} = Keila.Repo.get(Keila.Contacts.Contact, message.contact_id)
  end

  defp post_message_webhook(conn, type, data \\ %{}, secret \\ @webhook_secret) do
    data =
      Map.merge(
        %{
          "account_id" => "00000000-aaaa-bbbb-cccc-000000000002",
          "event" => String.replace_prefix(type, "message.", "on_"),
          "from" => "peter@example.com",
          "recipient" => "lois@example.com",
          "subject" => "Hello Lois",
          "message_id_header" => "<test@example.com>",
          "id" => @receipt
        },
        data
      )

    post_webhook(conn, type, data, secret)
  end

  defp post_complaint_webhook(conn, secret \\ @webhook_secret) do
    data = %{
      "account_id" => "00000000-aaaa-bbbb-cccc-000000000002",
      "origin" => "recipient",
      "reason" => "FBL Complaint Report",
      "recipient" => "lois@example.com",
      "sending_domain" => "example.com",
      "created_at" => "2026-12-03T09:50:16.687031Z",
      "expires_at" => "2036-12-03T09:50:16.687031Z"
    }

    post_webhook(conn, "suppression.created", data, secret)
  end

  defp post_webhook(conn, type, data, secret) do
    body =
      Jason.encode!(%{
        "type" => type,
        "webhook_id" => "00000000-aaaa-bbbb-cccc-000000000003",
        "timestamp" => "2026-12-03T09:50:16.687031577Z",
        "data" => data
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
