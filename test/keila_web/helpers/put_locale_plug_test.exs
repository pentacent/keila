defmodule KeilaWeb.PutLocalePlugTest do
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn
  alias KeilaWeb.PutLocalePlug

  defp request(accept_language) do
    conn(:get, "/")
    |> init_test_session(%{})
    |> fetch_query_params()
    |> put_req_header("accept-language", accept_language)
    |> PutLocalePlug.call([])
  end

  @tag :put_locale_plug
  test "uses the locale with the highest quality from the accept-language header" do
    request("fr;q=0.5, de;q=0.8")
    assert Gettext.get_locale() == "de"
  end

  @tag :put_locale_plug
  test "handles languages with repeated quality values" do
    request("zh;q=0.8;q=0.8, fr;q=0.5, de;q=0.7;q=0.9")
    assert Gettext.get_locale() == "de"
  end
end
