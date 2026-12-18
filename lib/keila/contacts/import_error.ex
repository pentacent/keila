defmodule Keila.Contacts.ImportError do
  @moduledoc """
  Raised when a contact import fails. The `message` is shown to the user.
  """
  use KeilaWeb.Gettext

  defexception [:message, :line, :column]

  @type t :: %__MODULE__{}

  @doc """
  Row with an invalid changeset.
  """
  @spec invalid_row(Ecto.Changeset.t(), pos_integer()) :: t()
  def invalid_row(changeset = %{errors: [{field, {message, _}} | _]}, line) do
    email = Ecto.Changeset.get_field(changeset, :email)

    row_error(email, line, gettext("Field %{field}: %{message}", field: field, message: message))
  end

  @doc """
  Row whose email belongs to another stored contact.
  """
  @spec email_taken(String.t(), pos_integer()) :: t()
  def email_taken(email, line) do
    message =
      gettext("Field %{field}: %{message}", field: :email, message: "has already been taken")

    row_error(email, line, message)
  end

  @doc """
  Row for a contact that an earlier row already imports.
  """
  @spec duplicate_contact(String.t() | nil, pos_integer(), pos_integer()) :: t()
  def duplicate_contact(email, line, first_line) do
    row_error(email, line, gettext("same contact as line %{line}", line: first_line))
  end

  @doc """
  Row that is not valid UTF-8.
  """
  @spec invalid_utf8(pos_integer()) :: t()
  def invalid_utf8(line) do
    message =
      gettext("Error importing contact in line %{line}: %{message}",
        line: line,
        message: gettext("the file must be UTF-8 encoded")
      )

    %__MODULE__{message: message, line: line}
  end

  @doc """
  Batch of rows rejected by the database.
  """
  @spec database_error(Postgrex.Error.t(), pos_integer(), pos_integer()) :: t()
  def database_error(error, first_line, last_line) do
    message =
      gettext("Error importing contacts in lines %{first} to %{last}: %{message}",
        first: first_line,
        last: last_line,
        message: database_error_message(error)
      )

    %__MODULE__{message: message}
  end

  defp database_error_message(%Postgrex.Error{postgres: %{code: :unique_violation}}),
    do: gettext("duplicate entry")

  defp database_error_message(%Postgrex.Error{
         postgres: %{code: :check_violation, constraint: "max_data_size"}
       }),
       do: gettext("Field %{field}: %{message}", field: :data, message: "max 8 KB data allowed")

  defp database_error_message(_error), do: gettext("unknown data error")

  defp row_error(email, line, message) do
    message =
      gettext("Error importing contact in line %{line} (email: %{email}): %{message}",
        line: line,
        message: message,
        email: email
      )

    %__MODULE__{message: message, line: line}
  end
end
