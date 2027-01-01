require Keila

Keila.if_cloud do
  defmodule KeilaCloud.TermsWebTest do
    use KeilaWeb.ConnCase

    alias Keila.Accounts.Account
    alias Keila.Repo
    alias KeilaCloud.Terms

    @project_index_link ~s(href="/projects/new")

    setup do
      on_exit(&Terms.clear_version_cache/0)
      create_version!(~D[2026-11-23], %{required: true, acceptance_deadline: Date.utc_today()})
      :ok
    end

    describe "sign up" do
      setup do
        with_seed()
        :ok
      end

      test "states that signing up means accepting the terms", %{conn: conn} do
        conn = get(conn, Routes.auth_path(conn, :register))
        assert html_response(conn, 200) =~ "https://example.com/dpa-2026-11-23-en"
      end

      test "records an acceptance for the new account", %{conn: conn} do
        params = %{"email" => "peter@example.com", "password" => "BatteryHorseStaple"}

        post(conn, Routes.auth_path(conn, :register),
          user: params,
          "h-captcha-response": "10000000-aaaa-bbbb-cccc-000000000001"
        )

        {:ok, user} = Keila.Auth.find_user_by_credentials(params)
        account = Keila.Accounts.get_user_account(user.id)
        assert account.accepted_terms_version == ~D[2026-11-23]
      end
    end

    describe "gate" do
      setup :login

      test "is shown to an account without acceptance", %{conn: conn} do
        html = conn |> get("/projects/new") |> html_response(200)
        assert gate?(html)
        assert html =~ ~s(value="2026-11-23")
        assert html =~ ~s(value="/projects/new")
        assert html =~ "hello@keila.io"
        assert html =~ Routes.auth_path(conn, :logout)
      end

      test "offers Remind me later to a legacy account that has not dismissed",
           %{conn: conn, account: account} do
        put_legacy_acceptance(account)
        html = conn |> get("/") |> html_response(200)
        assert gate?(html)
        assert html =~ "https://example.com/terms-2026-11-23"
        assert html =~ "https://example.com/dpa-2026-11-23"
        assert html =~ "https://example.com/privacy-2026-11-23"
        assert html =~ "Remind me later"
      end

      test "is shown in place of a form submission when acceptance is required",
           %{conn: conn} do
        conn = post(conn, Routes.project_path(conn, :post_new), project: %{name: "Quahog News"})
        html = html_response(conn, 200)
        assert gate?(html)
        assert html =~ ~s(name="return_to" value="/")
      end

      test "is shown again once the dismissal is older than 24 hours",
           %{conn: conn, account: account} do
        put_legacy_acceptance(account)
        dismissed_at = System.system_time(:second) - 86_401
        conn = conn |> recycle() |> init_test_session(%{terms_dismissed_at: dismissed_at})
        assert conn |> get("/") |> html_response(200) |> gate?()
      end

      test "ignores a dismissal after the deadline", %{conn: conn, account: account} do
        put_legacy_acceptance(account)

        create_version!(~D[2027-03-01], %{
          required: true,
          acceptance_deadline: Date.add(Date.utc_today(), -1)
        })

        conn =
          conn
          |> recycle()
          |> init_test_session(%{terms_dismissed_at: System.system_time(:second)})

        assert conn |> get("/") |> html_response(200) |> gate?()
      end

      test "lets a legacy account submit forms without a dismissal",
           %{conn: conn, account: account} do
        put_legacy_acceptance(account)
        conn = post(conn, Routes.project_path(conn, :post_new), project: %{name: "Quahog News"})
        assert redirected_to(conn, 302) =~ "/projects/"
      end

      test "keeps the account page reachable", %{conn: conn} do
        html = conn |> get(Routes.account_path(conn, :edit)) |> html_response(200)
        assert html =~ "View Terms of Service"
      end

      test "keeps logout reachable", %{conn: conn} do
        conn = get(conn, Routes.auth_path(conn, :logout))
        conn = get(recycle(conn), "/")
        assert redirected_to(conn, 302) == Routes.auth_path(conn, :login)
      end
    end

    test "does not gate a user without an account", %{conn: conn} do
      with_seed()
      conn = with_login(conn, user: insert!(:activated_user))
      assert conn |> get("/") |> html_response(200) =~ @project_index_link
    end

    describe "accepting and dismissing" do
      setup :login

      test "accepting records the acceptance and returns to the requested page",
           %{conn: conn, account: account} do
        conn = post(conn, "/account/terms", version: "2026-11-23", return_to: "/projects/new")
        assert redirected_to(conn, 302) == "/projects/new"
        assert Repo.get(Account, account.id).accepted_terms_version == ~D[2026-11-23]
        assert conn |> recycle() |> get("/") |> html_response(200) =~ @project_index_link
      end

      test "accepting records the submitted version, not a newer one",
           %{conn: conn, account: account} do
        create_version!(~D[2027-03-01], %{required: true})
        conn = post(conn, "/account/terms", version: "2026-11-23", return_to: "/")
        assert Repo.get(Account, account.id).accepted_terms_version == ~D[2026-11-23]
        assert conn |> recycle() |> get("/") |> html_response(200) |> gate?()
      end

      test "accepting does not return to another host", %{conn: conn} do
        for return_to <- ["//example.com", "/\\example.com"] do
          conn = post(conn, "/account/terms", version: "2026-11-23", return_to: return_to)
          assert redirected_to(conn, 302) == "/account/terms"
        end
      end

      test "Remind me later lets a legacy account through", %{conn: conn, account: account} do
        put_legacy_acceptance(account)
        conn = post(conn, "/account/terms/dismiss", return_to: "/")
        assert redirected_to(conn, 302) == "/"
        assert conn |> recycle() |> get("/") |> html_response(200) =~ @project_index_link
      end

      test "Remind me later has no effect when acceptance is required", %{conn: conn} do
        conn = post(conn, "/account/terms/dismiss", return_to: "/")
        assert conn |> recycle() |> get("/") |> html_response(200) |> gate?()
      end
    end

    describe "terms overview" do
      setup :login

      test "links the documents of the accepted version",
           %{conn: conn, user: user, account: account} do
        {:ok, _} = Terms.record_acceptance(account.id, user.id, ~D[2026-11-23])
        html = conn |> get("/account/terms") |> html_response(200)
        assert html =~ "https://example.com/terms-2026-11-23-en"
        assert html =~ "https://example.com/terms-2026-11-23-de"
        assert html =~ "https://example.com/dpa-2026-11-23"
        assert html =~ "https://example.com/tom-2026-11-23"
        assert html =~ "https://example.com/subprocessors-2026-11-23"
        assert html =~ "https://example.com/privacy-2026-11-23"
      end

      test "offers a newer version for acceptance",
           %{conn: conn, user: user, account: account} do
        {:ok, _} = Terms.record_acceptance(account.id, user.id, ~D[2026-11-23])
        create_version!(~D[2027-03-01])
        html = conn |> get("/account/terms") |> html_response(200)
        assert html =~ "https://example.com/terms-2026-11-23"
        assert html =~ "https://example.com/terms-2027-03-01"
        assert html =~ ~s(value="2027-03-01")
      end

      test "is reachable while acceptance is required", %{conn: conn} do
        html = conn |> get("/account/terms") |> html_response(200)
        refute gate?(html)
        assert html =~ "https://example.com/terms-2026-11-23"
        assert html =~ ~s(action="/account/terms")
      end

      test "accepting records the newer version",
           %{conn: conn, user: user, account: account} do
        {:ok, _} = Terms.record_acceptance(account.id, user.id, ~D[2026-11-23])
        create_version!(~D[2027-03-01])
        conn = post(conn, "/account/terms", version: "2027-03-01")
        assert redirected_to(conn, 302) == "/account/terms"
        assert Repo.get(Account, account.id).accepted_terms_version == ~D[2027-03-01]
      end
    end

    defp gate?(html), do: html =~ "updated our terms"

    defp login(%{conn: conn}) do
      conn = with_login(conn)
      user = conn.assigns.current_user
      account = Keila.Accounts.get_user_account(user.id)
      %{conn: conn, user: user, account: account}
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

    defp put_legacy_acceptance(account) do
      account
      |> Ecto.Changeset.change(accepted_terms_version: ~D[2026-04-15])
      |> Repo.update!()
    end
  end
end
