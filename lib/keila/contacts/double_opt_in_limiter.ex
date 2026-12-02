defmodule Keila.Contacts.DoubleOptInLimiter do
  @moduledoc """
  This module contains logic for automatically limiting the sending of messages
  from double opt-in forms.
  """

  use Keila.Repo
  alias Keila.Contacts.Form
  alias Keila.Contacts.FormParams

  @doc """
  Returns `true` if a double opt-in message may be sent to `email` for the Form
  with the given `form_id`.
  """
  @spec sending_message_allowed?(Form.id(), String.t()) :: boolean()
  def sending_message_allowed?(form_id, email) do
    count_form_params(form_id, email) <= config(:max_messages_per_email_and_form) and
      count_forms(email) <= config(:max_forms_per_email)
  end

  defp count_form_params(form_id, email) do
    from(fp in FormParams,
      where: fp.form_id == ^form_id and fp.email == ^email,
      select: count(fp.id)
    )
    |> Repo.one()
  end

  defp count_forms(email) do
    from(fp in FormParams, where: fp.email == ^email, select: count(fp.form_id, :distinct))
    |> Repo.one()
  end

  defp config(key) do
    Application.get_env(:keila, __MODULE__) |> Keyword.fetch!(key)
  end
end
