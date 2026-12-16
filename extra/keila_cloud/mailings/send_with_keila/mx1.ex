require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeila.Mx1 do
    @moduledoc """
    This module handles domain setup and Swoosh configuration
    for the MX1 server using AhaSend.
    """

    alias KeilaCloud.Mailings.SendWithKeila
    alias KeilaCloud.Mailings.SendWithKeila.AccountSettingsCache
    alias KeilaCloud.Mailings.SendWithKeila.Mx1.SubAccount
    alias Keila.Mailings
    alias Keila.Mailings.Sender

    @base_url "https://api.ahasend.com"

    @doc """
    Sets up a domain in AhaSend for the given sender.

    Creates the AhaSend domain if not already created as a marketing domain with
    return path and DKIM key, then checks the DNS records of the domain.

    Returns {:ok, updated_sender} on success, {:error, reason} on failure.
    """
    def set_up_domain(sender) do
      sub_account = sub_account(sender)

      with :ok <- ensure_domain_is_set(sender),
           :ok <- create_domain(sender, sub_account),
           {:ok, dns_valid?} <- check_dns(sender, sub_account) do
        update_sender_set_up_at(sender, sub_account, dns_valid?)
      end
    end

    @doc """
    Returns `true` if MX1 is enabled for the given sender.

    MX1 is enabled if there is a sub-account for the Account of the sender.
    It is never enabled for legacy senders.
    """
    @spec enabled?(Sender.t()) :: boolean()
    def enabled?(%{config: %{swk_is_legacy: true}}), do: false
    def enabled?(sender), do: not is_nil(sub_account(sender))

    @doc """
    Sets up a domain in AhaSend (see `set_up_domain/1`) for the given sender but only if
    MX1 is enabled for the sender and the domain has been verified.
    Returns `{:ok, sender}` otherwise.
    """
    @spec maybe_set_up_domain(Sender.t()) :: {:ok, Sender.t()} | {:error, any()}
    def maybe_set_up_domain(sender) do
      if enabled?(sender) && sender.config.swk_domain_verified_at do
        set_up_domain(sender)
      else
        {:ok, sender}
      end
    end

    @doc """
    Returns the Swoosh configuration for the given sender.
    """
    def to_swoosh_config(sender) do
      sub_account = sub_account(sender)

      [
        adapter: Swoosh.Adapters.AhaSend,
        api_key: sub_account.api_key,
        account_id: sub_account.ahasend_account_id
      ]
    end

    @doc """
    Disables AhaSend open and click tracking.
    """
    def put_provider_options(email, _sender) do
      Swoosh.Email.put_provider_option(email, :tracking, %{open: false, click: false})
    end

    @doc false
    def request(account_id, api_key, method, path, opts \\ []) do
      url = @base_url <> "/v2/accounts/#{account_id}" <> path

      Req.request([method: method, url: url, auth: {:bearer, api_key}] ++ opts)
    end

    # Returns the sub-account of the Account of the sender, or the default
    # sub-account if the Account has none.
    defp sub_account(sender) do
      case AccountSettingsCache.get(sender.project_id) do
        {_account_id, _settings, sub_account} -> sub_account
        nil -> nil
      end
    end

    defp ensure_domain_is_set(%{config: %{swk_domain: domain}})
         when is_binary(domain) and domain != "",
         do: :ok

    defp ensure_domain_is_set(_), do: {:error, "swk domain not set"}

    defp create_domain(sender, sub_account) do
      selector =
        sender |> SendWithKeila.subdomain(:dkim1) |> String.replace_suffix("._domainkey", "")

      data = %{
        "domain" => sender.config.swk_domain,
        "return_path_subdomain" => SendWithKeila.subdomain(sender, :mx1),
        "dkim_private_key" => dkim_private_key_pem(),
        "dkim_selector" => selector,
        "sending_type" => "marketing"
      }

      case sub_account_request(sub_account, :post, "/domains", json: data) do
        {:ok, %{status: 201}} -> :ok
        {:ok, %{status: 409}} -> :ok
        other -> {:error, {"failed to create domain", other}}
      end
    end

    defp dkim_private_key_pem() do
      der = Base.decode64!(dkim_private_key())

      :public_key.pem_encode([{:RSAPrivateKey, der, :not_encrypted}])
    end

    defp dkim_private_key() do
      Application.get_env(:keila, __MODULE__)[:dkim_private_key]
    end

    defp check_dns(sender, sub_account) do
      domain = sender.config.swk_domain

      case sub_account_request(sub_account, :post, "/domains/#{domain}/check-dns") do
        {:ok, %{status: 200, body: %{"dns_valid" => dns_valid?}}} -> {:ok, dns_valid?}
        other -> {:error, {"failed to check domain DNS", other}}
      end
    end

    defp sub_account_request(sub_account, method, path, opts \\ []) do
      request(sub_account.ahasend_account_id, sub_account.api_key, method, path, opts)
    end

    # Updates the sender with the setup timestamp and the sub-account of the setup.
    # Only sets swk_mx1_set_up_at when the DNS records of the domain are valid.
    # Preserves existing timestamp if already set.
    defp update_sender_set_up_at(sender, sub_account, dns_valid?) do
      now = DateTime.utc_now(:second)

      set_up_at =
        if dns_valid? do
          sender.config.swk_mx1_set_up_at || now
        else
          nil
        end

      updated_config = %{
        id: sender.config.id,
        swk_mx1_set_up_at: set_up_at,
        swk_mx1_sub_account_id: sub_account.id
      }

      case Mailings.update_sender(sender.id, %{config: updated_config},
             config_cast_opts: [with: &SendWithKeila.private_changeset/2],
             skip_callback: true
           ) do
        {:ok, updated_sender} -> {:ok, updated_sender}
        {:error, reason} -> {:error, "Failed to update sender: #{inspect(reason)}"}
      end
    end

    @doc """
    Returns `true` if the domain of the sender has been verified and set up in
    the AhaSend sub-account of its Account.
    """
    @spec domain_set_up?(Sender.t()) :: boolean()
    def domain_set_up?(sender = %{config: config}) do
      case sub_account(sender) do
        %SubAccount{id: sub_account_id} ->
          not is_nil(config.swk_domain_verified_at) and not is_nil(config.swk_mx1_set_up_at) and
            config.swk_mx1_sub_account_id == sub_account_id

        nil ->
          false
      end
    end

    def from(sender) do
      {sender.from_name, sender.from_email}
    end

    def reply_to(sender) do
      if sender.reply_to_email, do: {sender.reply_to_name, sender.reply_to_email}
    end

    @doc """
    Returns the global MX1 rate limits.
    """
    @spec rate_limits() :: keyword()
    def rate_limits() do
      Application.get_env(:keila, __MODULE__, [])
      |> Keyword.get(:rate_limits, [])
    end

    @doc """
    Returns the configuration for verifying AhaSend webhook requests for the
    given sender.
    """
    @spec webhook_config(Sender.t()) :: keyword()
    def webhook_config(sender) do
      [secret: sub_account(sender).webhook_secret]
    end
  end
end
