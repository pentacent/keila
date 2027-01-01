require Keila

Keila.if_cloud do
  defmodule KeilaCloud.TermsTest do
    use Keila.DataCase, async: false

    alias Keila.Accounts.Account
    alias KeilaCloud.Terms

    setup do
      on_exit(&Terms.clear_version_cache/0)
      %{account: insert!(:account), user: insert!(:user, email: "peter@example.com")}
    end

    test "status is :accepted when no version is required" do
      create_version!(~D[2026-11-23])
      assert Terms.acceptance_status(nil, ~D[2026-12-01]) == :accepted
    end

    test "create_version/1 moves the required flag to the new version" do
      create_version!(~D[2026-11-23], %{required: true})
      create_version!(~D[2027-03-01], %{required: true})
      assert Terms.get_required_version().date == ~D[2027-03-01]
    end

    describe "with a required version" do
      setup do
        create_version!(~D[2026-11-23], %{required: true, acceptance_deadline: ~D[2026-12-31]})
        :ok
      end

      test "record_acceptance/3 stores the version, the user and their email",
           %{account: account, user: user} do
        assert {:ok, acceptance} = Terms.record_acceptance(account.id, user.id, ~D[2026-11-23])
        assert acceptance.version == ~D[2026-11-23]
        assert acceptance.user_id == user.id
        assert acceptance.user_email == "peter@example.com"
        assert Repo.get(Account, account.id).accepted_terms_version == ~D[2026-11-23]
      end

      test "status is :required without any acceptance" do
        assert Terms.acceptance_status(nil, ~D[2026-12-01]) == :required
      end

      test "status is :optional for a legacy acceptance on the deadline day" do
        assert Terms.acceptance_status(~D[2026-04-15], ~D[2026-12-31]) == :optional
      end

      test "status is :required for a legacy acceptance on the day after the deadline" do
        assert Terms.acceptance_status(~D[2026-04-15], ~D[2027-01-01]) == :required
      end

      test "status is :accepted once the required version has been accepted" do
        assert Terms.acceptance_status(~D[2026-11-23], ~D[2027-06-01]) == :accepted
      end

      test "a newer version that is not required keeps accounts on the required version accepted" do
        create_version!(~D[2027-03-01])
        assert Terms.acceptance_status(~D[2026-11-23], ~D[2027-06-01]) == :accepted
      end

      test "record_acceptance/3 keeps a later accepted version on the account",
           %{account: account, user: user} do
        create_version!(~D[2027-03-01])
        {:ok, _} = Terms.record_acceptance(account.id, user.id, ~D[2027-03-01])
        {:ok, _} = Terms.record_acceptance(account.id, user.id, ~D[2026-11-23])
        assert Repo.get(Account, account.id).accepted_terms_version == ~D[2027-03-01]
      end
    end

    test "status is :required for an earlier acceptance when the required version has no deadline" do
      create_version!(~D[2026-11-23], %{required: true})
      assert Terms.acceptance_status(~D[2026-04-15], ~D[2026-12-01]) == :required
    end

    defp create_version!(date, attrs \\ %{}) do
      {:ok, version} =
        %{
          date: date,
          terms: document_urls("terms", date),
          dpa: document_urls("dpa", date),
          tom: document_urls("tom", date),
          subprocessors: document_urls("subprocessors", date),
          privacy_policy: document_urls("privacy", date)
        }
        |> Map.merge(attrs)
        |> Terms.create_version()

      version
    end

    defp document_urls(document, date) do
      %{
        en: "https://example.com/#{document}-#{date}-en",
        de: "https://example.com/#{document}-#{date}-de"
      }
    end
  end
end
