defmodule KeilaWeb.AhaSendWebhookController do
  use KeilaWeb, :controller
  use Keila.Repo
  require Logger
  alias Keila.Mailings
  alias Keila.Mailings.Message
  alias Keila.Mailings.SenderAdapters
  alias Keila.Mailings.SenderAdapters.AhaSend

  plug :put_resource
  plug :authorize

  @spec webhook(Plug.Conn.t(), map()) :: Plug.Conn.t()
  @complaint_reason "FBL Complaint Report"

  @hard_bounce_classifications ["InvalidRecipient", "BadDomain", "InactiveMailbox"]

  @spec webhook(Plug.Conn.t(), map()) :: Plug.Conn.t()

  def webhook(conn, %{"type" => "suppression.created", "data" => %{"reason" => @complaint_reason}}) do
    Mailings.handle_message_complaint(conn.assigns.message.id, %{"type" => "ahasend"})

    conn |> send_resp(200, "")
  end

  def webhook(conn, params = %{"type" => "message.bounced"}) do
    data = event_data(params)

    if hard_bounce?(params["data"]["delivery_attempt"]) do
      Mailings.handle_message_hard_bounce(conn.assigns.message.id, data)
    else
      Mailings.handle_message_soft_bounce(conn.assigns.message.id, data)
    end

    conn |> send_resp(200, "")
  end

  def webhook(conn, params = %{"type" => type})
      when type in ["message.failed", "message.suppressed"] do
    Mailings.handle_message_soft_bounce(conn.assigns.message.id, event_data(params))

    conn |> send_resp(200, "")
  end

  def webhook(conn, _) do
    conn |> send_resp(200, "")
  end

  defp hard_bounce?(%{"classification" => classification})
       when classification in @hard_bounce_classifications,
       do: true

  defp hard_bounce?(%{"classification" => classification})
       when is_binary(classification) and classification != "Uncategorized",
       do: false

  # Bounces with `Uncategorized` or no classification are classified by their SMTP code.
  defp hard_bounce?(%{"smtp_code" => smtp_code}) when smtp_code in 400..499, do: false
  defp hard_bounce?(%{"enhanced_status_code" => "4." <> _}), do: false
  defp hard_bounce?(_delivery_attempt), do: true

  defp event_data(%{"data" => data}) do
    %{
      "type" => "ahasend",
      "ahasend_classification" => get_in(data, ["delivery_attempt", "classification"]),
      "smtp_code" => get_in(data, ["delivery_attempt", "smtp_code"]),
      "enhanced_status_code" => get_in(data, ["delivery_attempt", "enhanced_status_code"])
    }
  end

  defp put_resource(conn = %{body_params: %{"data" => %{"id" => receipt}}}, _opts)
       when is_binary(receipt) do
    from(m in Message, where: m.receipt == ^receipt, preload: :sender)
    |> Repo.all()
    |> assign_messages(conn)
  end

  # Suppression events don't have a message ID. We look up the latest message sent
  # to the recipient by every sender of the sending domain. The message of the
  # sender whose webhook secret matches the request is selected in `authorize/2`.
  defp put_resource(
         conn = %{
           body_params: %{
             "type" => "suppression.created",
             "data" => %{
               "reason" => @complaint_reason,
               "recipient" => recipient,
               "sending_domain" => sending_domain
             }
           }
         },
         _opts
       )
       when is_binary(recipient) and is_binary(sending_domain) do
    from(m in Message,
      join: c in assoc(m, :contact),
      join: s in assoc(m, :sender),
      where: c.email == ^recipient,
      where: fragment("split_part(?, '@', 2)", s.from_email) == ^sending_domain,
      where: not is_nil(m.sent_at),
      distinct: m.sender_id,
      order_by: [desc: m.sent_at],
      preload: [sender: s]
    )
    |> Repo.all()
    |> Enum.sort_by(& &1.sent_at, {:desc, DateTime})
    |> assign_messages(conn)
  end

  defp put_resource(conn, _opts) do
    conn |> send_resp(200, "") |> halt()
  end

  defp assign_messages([], conn), do: conn |> send_resp(200, "") |> halt()
  defp assign_messages(messages, conn), do: assign(conn, :messages, messages)

  # Assigns the first message with a sender whose webhook secret matches the
  # signature of the request.
  defp authorize(conn, _opts) do
    messages = conn.assigns.messages

    case Enum.find(messages, &valid_signature?(conn, &1.sender)) do
      message = %Message{} ->
        assign(conn, :message, message)

      nil ->
        message_ids = Enum.map_join(messages, ", ", & &1.id)
        Logger.warning("Ignored AhaSend webhook for messages #{message_ids}")

        conn |> send_resp(200, "") |> halt()
    end
  end

  defp valid_signature?(conn, sender) do
    with secret when is_binary(secret) <- webhook_secret(sender),
         [webhook_id] <- get_req_header(conn, "webhook-id"),
         [timestamp] <- get_req_header(conn, "webhook-timestamp"),
         [signatures] <- get_req_header(conn, "webhook-signature"),
         raw_body when is_binary(raw_body) <- conn.private[:keila_raw_body] do
      AhaSend.valid_webhook_signature?(signatures, secret, webhook_id, timestamp, raw_body)
    else
      _ -> false
    end
  end

  defp webhook_secret(nil), do: nil

  defp webhook_secret(sender) do
    adapter = SenderAdapters.get_adapter(sender.config.type)

    if function_exported?(adapter, :webhook_config, 1) do
      adapter.webhook_config(sender)[:secret]
    end
  end
end
