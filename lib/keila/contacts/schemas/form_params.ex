defmodule Keila.Contacts.FormParams do
  @moduledoc """
  FormParams hold the parameters for a `Keila.Contacts.Form` to be submitted
  again after a double opt-in process.
  """
  use Keila.Schema, prefix: "f_attr"
  alias Keila.Contacts.Form

  schema "contacts_form_params" do
    field :params, :map
    field :email, :string
    field :ip, Keila.Repo.IpAddress
    field :cancelled_at, :utc_datetime
    field :expires_at, :utc_datetime
    belongs_to :form, Form, type: Form.Id
    timestamps()
  end

  @doc """
  Returns a changeset for new FormParams. `email` is taken from `params`.

  ## Options
  - `:ip` - IP address of the client that submitted the form
  """
  @spec changeset(Form.id(), map(), Keyword.t()) :: Ecto.Changeset.t(t())
  def changeset(form_id, params, opts \\ []) do
    %__MODULE__{}
    |> change()
    |> put_change(:form_id, form_id)
    |> put_change(:params, params)
    |> put_change(:email, params[:email] || params["email"])
    |> put_change(:ip, Keyword.get(opts, :ip))
    |> maybe_put_expires_at()
  end

  @doc """
  Returns a changeset that sets `cancelled_at` to the current time.
  """
  @spec cancel_changeset(t()) :: Ecto.Changeset.t(t())
  def cancel_changeset(struct) do
    change(struct, cancelled_at: DateTime.utc_now(:second))
  end

  defp maybe_put_expires_at(changeset) do
    case get_field(changeset, :expires_at) do
      nil -> put_change(changeset, :expires_at, expires_at())
      _ -> changeset
    end
  end

  defp expires_at() do
    DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.add(retention_days(), :day)
  end

  @doc """
  Returns the number of days FormParams are retained, configured via
  the `DOUBLE_OPT_IN_RETENTION_DAYS` environment variable.
  """
  @spec retention_days() :: pos_integer()
  def retention_days() do
    Application.get_env(:keila, Keila.Contacts) |> Keyword.fetch!(:double_opt_in_retention_days)
  end
end
