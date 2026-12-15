require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeila.Mx1.SubAccounts do
    @moduledoc """
    This module provides functions for managing the AhaSend sub-accounts
    used by MX1.

    The main account API key  must have the scopes `sub-account-api-keys:write` and
    `sub-account-api-keys:delete`.
    """

    use Keila.Repo

    require Logger

    alias KeilaCloud.Mailings.SendWithKeila.AccountSettingsCache
    alias KeilaCloud.Mailings.SendWithKeila.Mx1
    alias KeilaCloud.Mailings.SendWithKeila.Mx1.SubAccount
    alias KeilaWeb.Router.Helpers, as: Routes

    @api_key_scopes [
      "messages:send:all",
      "domains:write",
      "webhooks:write:all",
      "webhooks:delete:all"
    ]

    @doc """
    Creates a sub-account for an existing AhaSend sub-account with a new API
    key and a new webhook.

    ## Params
    - `:name`
    - `:ahasend_account_id` - ID of the AhaSend sub-account
    - `:is_default` - `true` for the sub-account used by Accounts without a
      sub-account
    """
    @spec create_sub_account(map()) :: {:ok, SubAccount.t()} | {:error, term()}
    def create_sub_account(params) do
      changeset = SubAccount.creation_changeset(params)

      with {:ok, %{ahasend_account_id: ahasend_account_id}} <- apply_action(changeset, :insert),
           {:ok, api_key_params} <- request_api_key(ahasend_account_id),
           {:ok, webhook_params} <- request_webhook(ahasend_account_id, api_key_params.api_key) do
        changeset
        |> SubAccount.api_key_changeset(api_key_params)
        |> SubAccount.webhook_changeset(webhook_params)
        |> Repo.insert()
      end
    end

    @doc """
    Returns the sub-account specified by `id`.
    """
    @spec get_sub_account(SubAccount.id()) :: SubAccount.t() | nil
    def get_sub_account(id) do
      Repo.get(SubAccount, id)
    end

    @doc """
    Returns the sub-account used by Accounts without a sub-account.
    """
    @spec get_default_sub_account() :: SubAccount.t() | nil
    def get_default_sub_account() do
      from(s in SubAccount, where: s.is_default)
      |> Repo.one()
    end

    @doc """
    Replaces the API key of the sub-account specified by `id` with a new one
    and attempts to delete the previous API key.
    """
    @spec reset_api_key(SubAccount.id()) :: {:ok, SubAccount.t()} | {:error, term()}
    def reset_api_key(id) do
      sub_account = get_sub_account(id)
      %{ahasend_account_id: ahasend_account_id, api_key_id: previous_api_key_id} = sub_account

      with {:ok, params} <- request_api_key(ahasend_account_id),
           {:ok, updated_sub_account} <-
             sub_account |> SubAccount.api_key_changeset(params) |> update_sub_account() do
        delete_api_key(ahasend_account_id, previous_api_key_id)
        {:ok, updated_sub_account}
      end
    end

    @doc """
    Replaces the webhook of the sub-account specified by `id` with a new one
    and attempts to delete the previous webhook.
    """
    @spec reset_webhook(SubAccount.id()) :: {:ok, SubAccount.t()} | {:error, term()}
    def reset_webhook(id) do
      sub_account = get_sub_account(id)

      %{ahasend_account_id: ahasend_account_id, api_key: api_key, webhook_id: previous_webhook_id} =
        sub_account

      with {:ok, params} <- request_webhook(ahasend_account_id, api_key),
           {:ok, updated_sub_account} <-
             sub_account |> SubAccount.webhook_changeset(params) |> update_sub_account() do
        delete_webhook(ahasend_account_id, api_key, previous_webhook_id)
        {:ok, updated_sub_account}
      end
    end

    defp update_sub_account(changeset) do
      changeset
      |> Repo.update()
      |> tap(fn _result -> AccountSettingsCache.clear() end)
    end

    defp request_api_key(ahasend_account_id) do
      path = "/sub-accounts/#{ahasend_account_id}/api-keys"
      data = %{"label" => "Keila", "scopes" => @api_key_scopes}

      case parent_request(:post, path, json: data) do
        {:ok, %{status: 201, body: %{"id" => api_key_id, "secret_key" => api_key}}} ->
          {:ok, %{api_key: api_key, api_key_id: api_key_id}}

        other ->
          {:error, {"failed to create API key", other}}
      end
    end

    defp delete_api_key(ahasend_account_id, api_key_id) do
      path = "/sub-accounts/#{ahasend_account_id}/api-keys/#{api_key_id}"

      case parent_request(:delete, path) do
        {:ok, %{status: 200}} ->
          :ok

        other ->
          Logger.warning(
            "Failed to delete previous AhaSend API key #{api_key_id}: #{inspect(other)}"
          )
      end
    end

    defp request_webhook(ahasend_account_id, api_key) do
      data = %{
        "name" => "Keila",
        "url" => Routes.ahasend_webhook_url(KeilaWeb.Endpoint, :webhook),
        "scope" => "global",
        "on_bounced" => true,
        "on_failed" => true,
        "on_suppressed" => true,
        "on_suppression_created" => true
      }

      case Mx1.request(ahasend_account_id, api_key, :post, "/webhooks", json: data) do
        {:ok, %{status: 201, body: %{"id" => webhook_id, "secret" => webhook_secret}}} ->
          {:ok, %{webhook_secret: webhook_secret, webhook_id: webhook_id}}

        other ->
          {:error, {"failed to create webhook", other}}
      end
    end

    defp delete_webhook(ahasend_account_id, api_key, webhook_id) do
      case Mx1.request(ahasend_account_id, api_key, :delete, "/webhooks/#{webhook_id}") do
        {:ok, %{status: 200}} ->
          :ok

        other ->
          Logger.warning(
            "Failed to delete previous AhaSend webhook #{webhook_id}: #{inspect(other)}"
          )
      end
    end

    defp parent_request(method, path, opts \\ []) do
      config = Application.get_env(:keila, Mx1)

      Mx1.request(config[:account_id], config[:api_key], method, path, opts)
    end
  end
end
