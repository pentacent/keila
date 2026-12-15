require Keila

Keila.if_cloud do
  defmodule KeilaCloud.RuntimeConfig do
    defmacro __using__(_opts) do
      quote do
        updated_oban_plugins =
          update_in(
            Application.get_env(:keila, Oban)[:plugins],
            [
              Access.filter(&match?({Oban.Cron, _}, &1)),
              Access.elem(1),
              :crontab
            ],
            &[{"0 */5 * * *", KeilaCloud.Workers.SenderDomainVerificationCronWorker} | &1]
          )

        config :keila, Oban, queues: [domain_verification: 10], plugins: updated_oban_plugins

        config :keila, KeilaCloud.Billing,
          enabled: System.get_env("ENABLE_BILLING") in [1, "1", "true", "TRUE"]

        paddle_vendor = System.get_env("PADDLE_VENDOR")

        if paddle_vendor not in [nil, ""],
          do: config(:keila, KeilaCloud.Billing, paddle_vendor: paddle_vendor)

        paddle_environment = System.get_env("PADDLE_ENVIRONMENT")

        if paddle_environment not in [nil, ""],
          do: config(:keila, KeilaCloud.Billing, paddle_environment: paddle_environment)

        paddle_api_key = System.get_env("PADDLE_API_KEY")

        if paddle_api_key not in [nil, ""],
          do: config(:keila, KeilaCloud.Billing, paddle_api_key: paddle_api_key)

        config(:keila, KeilaCloud.Mailings.SendWithKeila.Mx1,
          api_key: System.get_env("SWK_AHASEND_API_KEY"),
          account_id: System.get_env("SWK_AHASEND_ACCOUNT_ID"),
          dkim_private_key: System.get_env("SWK_DKIM1_PRIVATE_KEY")
        )

        config(:keila, KeilaCloud.Mailings.SendWithKeila.Mx2,
          access_key: System.get_env("SWK_SES_ACCESS_KEY"),
          secret: System.get_env("SWK_SES_SECRET"),
          region: System.get_env("SWK_SES_REGION"),
          dkim_private_key: System.get_env("SWK_DKIM2_PRIVATE_KEY")
        )

        parse_rate_limits = fn rate_limits ->
          rate_limits
          |> Enum.reject(fn {_unit, limit} -> limit in [nil, ""] end)
          |> Enum.map(fn {unit, limit} -> {unit, String.to_integer(limit)} end)
        end

        # Default rate limits for Accounts without custom rate limits
        config(:keila, KeilaCloud.Mailings.SendWithKeila,
          default_rate_limits:
            parse_rate_limits.(
              hour: System.get_env("SWK_RATE_LIMIT_HOUR"),
              minute: System.get_env("SWK_RATE_LIMIT_MINUTE"),
              second: System.get_env("SWK_RATE_LIMIT_SECOND")
            )
        )

        # Rate limits for all unverified senders within an Account
        config(:keila, KeilaCloud.Mailings.SendWithKeila,
          unverified_rate_limits:
            parse_rate_limits.(
              hour: System.get_env("SWK_UNVERIFIED_RATE_LIMIT_HOUR"),
              minute: System.get_env("SWK_UNVERIFIED_RATE_LIMIT_MINUTE"),
              second: System.get_env("SWK_UNVERIFIED_RATE_LIMIT_SECOND")
            )
        )

        # Global MX1 rate limits
        config(:keila, KeilaCloud.Mailings.SendWithKeila.Mx1,
          rate_limits:
            parse_rate_limits.(
              hour: System.get_env("SWK_MX1_RATE_LIMIT_HOUR"),
              minute: System.get_env("SWK_MX1_RATE_LIMIT_MINUTE"),
              second: System.get_env("SWK_MX1_RATE_LIMIT_SECOND")
            )
        )

        # Global MX2 rate limits
        config(:keila, KeilaCloud.Mailings.SendWithKeila.Mx2,
          rate_limits:
            parse_rate_limits.(
              hour: System.get_env("SWK_MX2_RATE_LIMIT_HOUR"),
              minute: System.get_env("SWK_MX2_RATE_LIMIT_MINUTE"),
              second: System.get_env("SWK_MX2_RATE_LIMIT_SECOND")
            )
        )
      end
    end
  end
end
