defmodule JeopartyWeb.PageControllerTest do
  use JeopartyWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert redirected_to(conn) == "/users/log-in"
  end
end
