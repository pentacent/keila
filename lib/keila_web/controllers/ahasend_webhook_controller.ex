defmodule KeilaWeb.AhaSendWebhookController do
  use KeilaWeb, :controller
  use Keila.Repo
  alias Keila.Mailings
  alias Keila.Mailings.Message
  alias Keila.Mailings.SenderAdapters
  alias Keila.Mailings.SenderAdapters.AhaSend

  plug :put_resource
  plug :authorize

  @spec webhook(Plug.Conn.t(), map()) :: Plug.Conn.t()

  def webhook(conn, %{"type" => "message.bounced", "data" => %{"complaint" => complaint = %{}}}) do
    data = %{
      "type" => "ahasend",
      "ahasend_feedback_type" => complaint["feedback_type"],
      "ahasend_reporter" => complaint["reporter"]
    }

    Mailings.handle_message_complaint(conn.assigns.message.id, data)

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

  defp hard_bounce?(%{"classification" => classification}) when is_binary(classification),
    do: classification in ["InvalidRecipient", "BadDomain", "InactiveMailbox"]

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
    message =
      from(m in Message, where: m.receipt == ^receipt, preload: :sender)
      |> Repo.one()

    case message do
      %Message{} -> assign(conn, :message, message)
      nil -> conn |> send_resp(200, "") |> halt()
    end
  end

  defp put_resource(conn, _opts) do
    conn |> send_resp(200, "") |> halt()
  end

  # The request is verified with the webhook secret that the adapter of the
  # sender of the message returns.
  defp authorize(conn, _opts) do
    with secret when is_binary(secret) <- webhook_secret(conn.assigns.message.sender),
         [webhook_id] <- get_req_header(conn, "webhook-id"),
         [timestamp] <- get_req_header(conn, "webhook-timestamp"),
         [signatures] <- get_req_header(conn, "webhook-signature"),
         raw_body when is_binary(raw_body) <- conn.private[:keila_raw_body],
         true <-
           AhaSend.valid_webhook_signature?(signatures, secret, webhook_id, timestamp, raw_body) do
      conn
    else
      _ -> conn |> send_resp(403, "") |> halt()
    end
  end

  defp webhook_secret(sender) do
    adapter = SenderAdapters.get_adapter(sender.config.type)

    if function_exported?(adapter, :webhook_config, 1) do
      adapter.webhook_config(sender)[:secret]
    end
  end
end
