require Keila

Keila.if_cloud do
  defmodule KeilaWeb.CloudTermsController do
    use KeilaWeb, :controller

    alias KeilaCloud.Terms
    alias KeilaCloud.Terms.Version
    alias KeilaCloudWeb.RequireTermsAcceptancePlug

    def index(conn, _params) do
      accepted_date = conn.assigns.current_account.accepted_terms_version

      conn
      |> put_meta(:title, dgettext("cloud", "Terms of Service"))
      |> assign(:version_rows, build_version_rows(Terms.get_current_version(), accepted_date))
      |> render("index.html")
    end

    defp build_version_rows(nil, _accepted_date), do: []

    defp build_version_rows(%Version{date: date} = current_version, date) do
      [%{version: current_version, status: :accepted}]
    end

    defp build_version_rows(current_version, accepted_date) do
      # An accepted version without a Version, such as a legacy acceptance, is
      # omitted.
      accepted_rows =
        case accepted_date && Terms.get_version(accepted_date) do
          nil -> []
          accepted_version -> [%{version: accepted_version, status: :accepted}]
        end

      [%{version: current_version, status: :pending} | accepted_rows]
    end

    def accept(conn, %{"version" => version} = params) do
      %{current_account: account, current_user: user} = conn.assigns

      {:ok, _acceptance} =
        Terms.record_acceptance(account.id, user.id, Date.from_iso8601!(version))

      redirect(conn, to: return_path(params))
    end

    def dismiss(conn, params) do
      conn
      |> maybe_put_dismissal()
      |> redirect(to: return_path(params))
    end

    defp maybe_put_dismissal(conn) do
      case Terms.acceptance_status(conn.assigns.current_account.accepted_terms_version) do
        :optional -> RequireTermsAcceptancePlug.put_dismissal(conn)
        _status -> conn
      end
    end

    # `return_to` is set by the terms gate. Paths rejected by `redirect/2` fall
    # back to the terms page.
    defp return_path(%{"return_to" => "/" <> _ = path}) do
      if String.starts_with?(path, "//") or String.contains?(path, ["\\", "/%09", "/\t"]) do
        ~p"/account/terms"
      else
        path
      end
    end

    defp return_path(_params), do: ~p"/account/terms"
  end
end
