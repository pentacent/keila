defmodule KeilaWeb.BodyReaderTest do
  use ExUnit.Case, async: true
  alias KeilaWeb.BodyReader

  @parsers_opts Plug.Parsers.init(
                  parsers: [:json],
                  body_reader: {BodyReader, :read_body, [[keep_raw: ~w(/api/webhooks/example)]]},
                  json_decoder: Jason
                )

  @tag :body_reader
  test "keeps the raw body read by Plug.Parsers for requests to the given paths" do
    raw_body = ~s({"type": "message.bounced",  "data": {}})

    conn =
      Plug.Test.conn(:post, "/api/webhooks/example", raw_body)
      |> Plug.Conn.put_req_header("content-type", "application/json")
      |> Plug.Parsers.call(@parsers_opts)

    assert conn.private.keila_raw_body == raw_body
    assert conn.body_params == %{"type" => "message.bounced", "data" => %{}}
  end
end
