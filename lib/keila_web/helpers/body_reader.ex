defmodule KeilaWeb.BodyReader do
  @moduledoc """
  Body reader for `Plug.Parsers` that can keep the raw body of a request in
  `conn.private.keila_raw_body` if the request path is configured in `:keep_raw`.

      plug Plug.Parsers,
        parsers: [:json],
        body_reader: {KeilaWeb.BodyReader, :read_body, [[keep_raw: ~w(/foo)]]}

  ## Options
  - `:keep_raw` - list of request paths for which the raw body is kept
  """

  @spec read_body(Plug.Conn.t(), Keyword.t(), Keyword.t()) ::
          {:ok, binary(), Plug.Conn.t()} | {:more, binary(), Plug.Conn.t()} | {:error, term()}
  def read_body(conn, opts, reader_opts) do
    keep_raw = Keyword.get(reader_opts, :keep_raw, [])

    case Plug.Conn.read_body(conn, opts) do
      {:ok, body, conn} ->
        {:ok, body, maybe_put_raw_body(conn, body, keep_raw)}

      other ->
        other
    end
  end

  defp maybe_put_raw_body(conn, body, keep_raw) do
    if conn.request_path in keep_raw,
      do: Plug.Conn.put_private(conn, :keila_raw_body, body),
      else: conn
  end
end
