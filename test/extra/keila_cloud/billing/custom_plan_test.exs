require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Billing.CustomPlanTest do
    use KeilaWeb.ConnCase, async: false
    alias KeilaCloud.Billing

    @params %{
      "paddle_id" => "990001",
      "name" => "Custom",
      "monthly_credits" => "500000",
      "billing_interval" => "month"
    }

    describe "Billing.delete_custom_plan/1" do
      @tag :billing
      test "removes the custom plan of an account" do
        account = get_account()
        {:ok, _account} = Billing.update_custom_plan(account.id, @params)

        assert {:ok, _account} = Billing.delete_custom_plan(account.id)
        assert nil == Billing.get_custom_plan(account.id)
      end
    end

    describe "GET /account" do
      @tag :billing
      test "offers the custom plan to an account without subscription", %{conn: conn} do
        conn = with_login(conn)
        account = conn.assigns.current_account
        {:ok, _account} = Billing.update_custom_plan(account.id, @params)

        conn = get(conn, Routes.account_path(conn, :edit))

        assert html_response(conn, 200) =~ ~s{data-product="990001"}
      end
    end

    describe "POST /admin/users/:id/custom-plan" do
      @tag :billing
      test "sets the custom plan of the user's account", %{conn: conn} do
        {root, user} = with_seed()
        conn = with_login(conn, user: root)

        conn =
          post(conn, Routes.cloud_admin_path(conn, :update_user_custom_plan, user.id),
            custom_plan: @params
          )

        assert redirected_to(conn, 302) ==
                 Routes.cloud_admin_path(conn, :show_user_account_status, user.id)

        account = Keila.Accounts.get_user_account(user.id)
        assert %Billing.Plan{paddle_id: "990001"} = Billing.get_custom_plan(account.id)
      end
    end

    defp get_account() do
      {_root, user} = with_seed()
      Keila.Accounts.get_user_account(user.id)
    end
  end
end
