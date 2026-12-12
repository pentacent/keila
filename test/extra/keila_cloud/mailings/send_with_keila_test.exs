require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Mailings.SendWithKeilaTest do
    use Keila.DataCase, async: true
    alias KeilaCloud.Mailings.SendWithKeila

    describe "use_fallback_domain?/1" do
      @describetag :send_with_keila

      test "returns true for sender with shared/unverified domain" do
        sender = insert_sender!(known_shared_domain: true)
        assert SendWithKeila.use_fallback_domain?(sender)
      end

      test "returns false for sender with verified custom domain" do
        sender = insert_sender!(verified: true, mx2_set_up: true)
        refute SendWithKeila.use_fallback_domain?(sender)
      end

      test "returns true for sender with unverified custom domain" do
        sender = insert_sender!()
        assert SendWithKeila.use_fallback_domain?(sender)
      end

      test "returns true for sender with domain verified but MX2 not set up" do
        sender = insert_sender!(verified: true)
        assert SendWithKeila.use_fallback_domain?(sender)
      end
    end

    describe "sender_rate_limits/1" do
      @describetag :send_with_keila

      setup do
        user = insert!(:user)
        account = insert!(:account)
        :ok = Keila.Accounts.set_user_account(user.id, account.id)
        {:ok, project1} = Keila.Projects.create_project(user.id, params(:project))
        {:ok, project2} = Keila.Projects.create_project(user.id, params(:project))

        config = Application.get_env(:keila, SendWithKeila, [])
        on_exit(fn -> Application.put_env(:keila, SendWithKeila, config) end)

        Application.put_env(
          :keila,
          SendWithKeila,
          Keyword.merge(config,
            default_rate_limits: [hour: 15000, second: 15],
            unverified_rate_limits: [hour: 2500, second: 5]
          )
        )

        %{account: account, project1: project1, project2: project2}
      end

      test "returns lower rate limits for sender with shared/unverified domain", %{
        account: account,
        project1: project
      } do
        sender = insert_sender!(project: project, known_shared_domain: true)

        assert {{:account, account.id, :unverified}, [hour: 2500, second: 5]} ==
                 SendWithKeila.sender_rate_limits(sender)
      end

      test "returns higher rate limits for sender with verified custom domain", %{
        account: account,
        project1: project
      } do
        sender = insert_sender!(project: project, verified: true, mx2_set_up: true)

        assert {{:account, account.id}, [hour: 15000, second: 15]} ==
                 SendWithKeila.sender_rate_limits(sender)
      end

      test "returns lower rate limits for sender with unverified custom domain", %{
        account: account,
        project1: project
      } do
        sender = insert_sender!(project: project)

        assert {{:account, account.id, :unverified}, [hour: 2500, second: 5]} ==
                 SendWithKeila.sender_rate_limits(sender)
      end

      test "returns lower rate limits for sender with domain verified but MX2 not set up", %{
        account: account,
        project1: project
      } do
        sender = insert_sender!(project: project, verified: true)

        assert {{:account, account.id, :unverified}, [hour: 2500, second: 5]} ==
                 SendWithKeila.sender_rate_limits(sender)
      end

      test "returns rate limits from account settings", %{account: account, project1: project} do
        sender = insert_sender!(project: project, verified: true, mx2_set_up: true)

        {:ok, _account} =
          SendWithKeila.update_account_settings(account.id, %{
            rate_limit_per_hour: 100_000,
            rate_limit_per_second: 50
          })

        assert {{:account, account.id}, [hour: 100_000, second: 50]} ==
                 SendWithKeila.sender_rate_limits(sender)
      end

      test "returns same scope for all senders of an account", %{
        project1: project1,
        project2: project2
      } do
        sender1 =
          insert_sender!(
            project: project1,
            from_email: "peter@example.com",
            verified: true,
            mx2_set_up: true
          )

        sender2 =
          insert_sender!(
            project: project2,
            from_email: "lois@example.com",
            verified: true,
            mx2_set_up: true
          )

        assert {scope, _limits} = SendWithKeila.sender_rate_limits(sender1)
        assert {^scope, _limits} = SendWithKeila.sender_rate_limits(sender2)
      end
    end

    describe "partition_rate_limits/1" do
      @describetag :send_with_keila

      setup do
        config = Application.get_env(:keila, SendWithKeila.Mx2, [])
        on_exit(fn -> Application.put_env(:keila, SendWithKeila.Mx2, config) end)

        Application.put_env(
          :keila,
          SendWithKeila.Mx2,
          Keyword.put(config, :rate_limits, second: 80)
        )
      end

      test "returns MX2 rate limits" do
        sender = insert_sender!(verified: true, mx2_set_up: true)

        assert {SendWithKeila.Mx2, [second: 80]} == SendWithKeila.partition_rate_limits(sender)
      end
    end

    describe "from/1 and reply_to/1" do
      @describetag :send_with_keila

      test "uses fallback domain when domain not verified" do
        sender = insert_sender!(known_shared_domain: true) |> Map.put(:from_name, "Test User")
        fallback_email = SendWithKeila.fallback_from_email(sender)

        assert {"Test User", ^fallback_email} = SendWithKeila.from(sender)
        assert {"Test User", "test@mailbox.org"} = SendWithKeila.reply_to(sender)
      end

      test "uses original domain when fully verified" do
        sender =
          insert_sender!(verified: true, mx2_set_up: true) |> Map.put(:from_name, "Test User")

        assert {"Test User", "test@example.com"} = SendWithKeila.from(sender)
        assert nil == SendWithKeila.reply_to(sender)
      end

      test "handles reply_to when set" do
        sender =
          insert_sender!(verified: true, mx2_set_up: true)
          |> Map.put(:reply_to_email, "reply@example.com")
          |> Map.put(:reply_to_name, "Reply User")

        assert {"Reply User", "reply@example.com"} = SendWithKeila.reply_to(sender)
      end
    end

    describe "to_swoosh_config/1" do
      @describetag :send_with_keila

      test "returns config for verified sender" do
        sender = insert_sender!(verified: true, mx2_set_up: true)

        config = SendWithKeila.to_swoosh_config(sender)
        assert config[:adapter] == Swoosh.Adapters.AmazonSES
      end

      test "raises error for unverified from_email" do
        sender = insert_sender!() |> Map.put(:verified_from_email, nil)

        assert_raise FunctionClauseError, fn ->
          SendWithKeila.to_swoosh_config(sender)
        end
      end

      test "raises error when from_email doesn't match verified_from_email" do
        sender =
          insert_sender!()
          |> Map.put(:verified_from_email, "other@example.com")

        assert_raise FunctionClauseError, fn ->
          SendWithKeila.to_swoosh_config(sender)
        end
      end
    end

    defp insert_sender!(opts \\ []) do
      verified = Keyword.get(opts, :verified, false)
      mx2_set_up = Keyword.get(opts, :mx2_set_up, false)
      known_shared_domain = Keyword.get(opts, :known_shared_domain, false)
      now = DateTime.utc_now(:second)

      project =
        Keyword.get_lazy(opts, :project, fn -> insert!(:project, group: insert!(:group)) end)

      default_email = if known_shared_domain, do: "test@mailbox.org", else: "test@example.com"
      email = Keyword.get(opts, :from_email, default_email)

      insert!(:mailings_sender,
        project: project,
        from_email: email,
        verified_from_email: email,
        config: %{
          type: "send_with_keila",
          swk_domain: if(known_shared_domain, do: "mailbox.org", else: "example.com"),
          swk_domain_is_known_shared_domain: known_shared_domain,
          swk_domain_verified_at: if(verified, do: now, else: nil),
          swk_domain_checked_at: now,
          swk_mx2_set_up_at: if(mx2_set_up, do: now, else: nil)
        }
      )
    end
  end
end
