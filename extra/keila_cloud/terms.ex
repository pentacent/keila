require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Terms do
    @moduledoc """
    Module for handling Terms of Service acceptance in Keila Cloud.

    Versions are identified by their date and the version with the most
    recent date is automatically the current version.

    One version can be marked as required; its `acceptance_deadline` is the
    last day (UTC) on which Accounts with an earlier acceptance may postpone
    accepting it.

    Acceptance status:

    - `:accepted`: the required version or a newer one was accepted, or no
      version is required.
    - `:optional`: an earlier version was accepted and the deadline has not
      passed.
    - `:required`: otherwise.
    """

    use Keila.Repo

    alias Keila.Accounts.Account
    alias Keila.Auth.User
    alias KeilaCloud.Terms.Acceptance
    alias KeilaCloud.Terms.Version

    @type status :: :accepted | :optional | :required

    @versions_cache_key {__MODULE__, :versions}

    @doc "Returns the current version, or `nil` if there is no version."
    @spec get_current_version() :: Version.t() | nil
    def get_current_version, do: get_cached_versions().current

    @doc "Returns the required version, or `nil` if no version is required."
    @spec get_required_version() :: Version.t() | nil
    def get_required_version, do: get_cached_versions().required

    @doc "Returns the version with `date`, or `nil` if there is none."
    @spec get_version(Date.t()) :: Version.t() | nil
    def get_version(date), do: Repo.get_by(Version, date: date)

    @doc """
    Creates a version from `params`.

    If the new version is required, the previously required version is no
    longer required.
    """
    @spec create_version(map()) :: {:ok, Version.t()} | {:error, Ecto.Changeset.t()}
    def create_version(params) do
      changeset = Version.creation_changeset(params)

      result =
        Repo.transact(fn ->
          maybe_unset_required_version(changeset)
          Repo.insert(changeset)
        end)

      clear_version_cache()
      result
    end

    defp maybe_unset_required_version(changeset) do
      if get_field(changeset, :required) do
        from(v in Version, where: v.required)
        |> Repo.update_all(set: [required: false])
      end
    end

    @doc """
    Clears the cached current and required versions. They are loaded again on
    the next read.

    Call this after changing versions without `create_version/1`.
    """
    @spec clear_version_cache() :: :ok
    def clear_version_cache do
      :persistent_term.erase(@versions_cache_key)
      :ok
    end

    defp get_cached_versions do
      case :persistent_term.get(@versions_cache_key, nil) do
        nil ->
          versions = load_versions()
          :persistent_term.put(@versions_cache_key, versions)
          versions

        versions ->
          versions
      end
    end

    # Loads both with a single query so they come from the same snapshot.
    defp load_versions do
      versions = Repo.all(Version)

      %{
        current: Enum.max_by(versions, & &1.date, Date, fn -> nil end),
        required: Enum.find(versions, & &1.required)
      }
    end

    @doc """
    Records that the User with `user_id` has accepted the version dated
    `version` on behalf of the Account with `account_id`, and stores it as the
    Account's `accepted_terms_version` unless the Account has already accepted
    a later version.

    Raises if there is no version dated `version`. If the Account has already
    accepted this version, no acceptance is added.
    """
    @spec record_acceptance(Account.id(), User.id(), Date.t()) ::
            {:ok, Acceptance.t()} | {:error, Ecto.Changeset.t()}
    def record_acceptance(account_id, user_id, version) do
      user = Keila.Auth.get_user(user_id)
      %Version{} = get_version(version)

      changeset =
        Acceptance.creation_changeset(%{
          account_id: account_id,
          user_id: user_id,
          user_email: user.email,
          version: version
        })

      Repo.transact(fn ->
        with {:ok, acceptance} <- Repo.insert(changeset, on_conflict: :nothing) do
          put_accepted_terms_version(account_id, version)
          {:ok, acceptance}
        end
      end)
    end

    defp put_accepted_terms_version(account_id, version) do
      from(a in Account,
        where: a.id == ^account_id,
        where: is_nil(a.accepted_terms_version) or a.accepted_terms_version < ^version
      )
      |> Repo.update_all(set: [accepted_terms_version: version])
    end

    @doc """
    Returns the acceptance status on `today` of an Account whose latest
    accepted version is `accepted_date` (its `accepted_terms_version`).
    """
    @spec acceptance_status(Date.t() | nil, Date.t()) :: status()
    def acceptance_status(accepted_date, today \\ Date.utc_today()) do
      case get_required_version() do
        nil -> :accepted
        required_version -> required_version_status(accepted_date, required_version, today)
      end
    end

    defp required_version_status(nil, _required_version, _today), do: :required

    defp required_version_status(accepted_date, required_version, today) do
      cond do
        on_or_after?(accepted_date, required_version.date) -> :accepted
        postponable?(required_version, today) -> :optional
        true -> :required
      end
    end

    defp postponable?(%Version{acceptance_deadline: nil}, _today), do: false

    defp postponable?(%Version{acceptance_deadline: deadline}, today),
      do: on_or_after?(deadline, today)

    defp on_or_after?(date, other_date), do: Date.compare(date, other_date) in [:gt, :eq]
  end
end
