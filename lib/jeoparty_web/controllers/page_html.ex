defmodule JeopartyWeb.PageHTML do
  @moduledoc "HTML templates rendered by `JeopartyWeb.PageController`."
  use JeopartyWeb, :html

  embed_templates "page_html/*"
end
