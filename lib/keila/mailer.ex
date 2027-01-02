defmodule Keila.Mailer do
  use Swoosh.Mailer, otp_app: :keila
  alias Keila.Mailings.Sender
  alias Keila.Mailings.SharedSender

  @doc """
  Delivers an email using a given sender.
  """
  @spec deliver_with_sender(Swoosh.Email.t(), Sender.t() | SharedSender.t()) ::
          {:error, term()} | {:ok, term()}
  def deliver_with_sender(email, sender) do
    adapter = Keila.Mailings.SenderAdapters.get_adapter(sender.config.type)

    config =
      sender
      |> adapter.to_swoosh_config()
      |> Enum.filter(fn {_, v} -> not is_nil(v) end)

    # Swoosh may return an error or send an exit signal for different types of
    # invalid recipient email addresses. Since Swoosh 1.32 skips IDNA validation
    # for ASCII domains, also reject malformed recipient domain labels here.
    if not valid_recipient_domains?(email) do
      {:error, :invalid_email}
    else
      try do
        email
        |> put_from(sender, adapter)
        |> maybe_put_reply_to(sender, adapter)
        |> adapter.put_provider_options(sender)
        |> deliver(config)
        |> normalize_delivery_result()
      rescue
        e ->
          {:error, e}
      catch
        :exit, {:bad_label, _reason} ->
          {:error, :invalid_email}
      end
    end
  end

  defp normalize_delivery_result({:error, {stage, _}})
       when stage in [:smtp_rfc5322_parse, :smtp_rfc5322_scan] do
    {:error, :invalid_email}
  end

  defp normalize_delivery_result(result), do: result

  defp valid_recipient_domains?(%Swoosh.Email{to: recipients}) do
    Enum.all?(recipients, fn {_name, address} -> valid_domain?(address) end)
  end

  defp valid_domain?(address) do
    case String.split(address, "@") do
      [_local, domain] ->
        domain
        |> String.split(".")
        |> Enum.all?(fn label ->
          label != "" and
            not String.starts_with?(label, "-") and
            not String.ends_with?(label, "-")
        end)

      _ ->
        true
    end
  end

  defp put_from(email, sender, adapter) do
    from = adapter.from(sender)
    Swoosh.Email.from(email, from)
  end

  defp maybe_put_reply_to(email, sender, adapter) do
    reply_to = adapter.reply_to(sender)

    if reply_to do
      Swoosh.Email.reply_to(email, reply_to)
    else
      email
    end
  end
end
