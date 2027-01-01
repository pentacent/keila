require Keila

Keila.if_cloud do
  defmodule KeilaCloudWeb.RequireTermsAcceptancePlug do
    @moduledoc """
    Plug for ensuring the current Account has accepted the Terms of Service.

    Renders the terms gate in place of the requested page if the acceptance
    status of the current Account is `:required`, or if it is `:optional` for
    a GET request and the terms were not dismissed in the last 24 hours.
    """

    import Plug.Conn

    alias KeilaCloud.Terms

    @session_key :terms_dismissed_at
    @dismissal_ttl 86_400

    @spec init(list()) :: list()
    def init(opts), do: opts

    @spec call(Plug.Conn.t(), list()) :: Plug.Conn.t()
    def call(conn, _opts) do
      case conn.assigns.current_account do
        nil -> conn
        account -> check_acceptance(conn, Terms.acceptance_status(account.accepted_terms_version))
      end
    end

    @doc """
    Stores the dismissal of the terms gate in the session.
    """
    @spec put_dismissal(Plug.Conn.t()) :: Plug.Conn.t()
    def put_dismissal(conn) do
      put_session(conn, @session_key, System.system_time(:second))
    end

    defp check_acceptance(conn, :accepted), do: conn

    defp check_acceptance(%{method: "GET"} = conn, :optional) do
      if dismissed?(conn), do: conn, else: render_gate(conn, :optional)
    end

    defp check_acceptance(conn, :optional), do: conn

    defp check_acceptance(conn, :required), do: render_gate(conn, :required)

    defp dismissed?(conn) do
      case get_session(conn, @session_key) do
        dismissed_at when is_integer(dismissed_at) ->
          System.system_time(:second) - dismissed_at < @dismissal_ttl

        _ ->
          false
      end
    end

    defp render_gate(conn, status) do
      conn
      |> Phoenix.Controller.put_root_layout(false)
      |> Phoenix.Controller.put_layout(false)
      |> Phoenix.Controller.put_view(KeilaWeb.CloudTermsView)
      |> Phoenix.Controller.render("gate.html",
        status: status,
        version: Terms.get_current_version(),
        return_to: return_to(conn)
      )
      |> halt()
    end

    defp return_to(%{method: "GET"} = conn), do: Phoenix.Controller.current_path(conn)
    defp return_to(_conn), do: "/"
  end
end
