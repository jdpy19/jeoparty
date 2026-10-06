defmodule JeopartyWeb.PageController do
  use JeopartyWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
