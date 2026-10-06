defmodule JeopartyWeb do
  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, components, channels, and so on.

  This can be used in your application as:

      use JeopartyWeb, :controller
      use JeopartyWeb, :html

  The definitions below will be executed for every controller,
  component, etc, so keep them short and clean, focused
  on imports, uses and aliases.

  Do NOT define functions inside the quoted expressions
  below. Instead, define additional modules and import
  those modules here.
  """

  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  def public_url(path, fallback_url \\ nil) do
    case Application.get_env(:jeoparty, :public_url) do
      public_url when is_binary(public_url) ->
        URI.merge(public_url, path) |> URI.to_string()

      _ ->
        fallback_url || path
    end
  end

  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
    end
  end

  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      use Gettext, backend: JeopartyWeb.Gettext

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  def live_view do
    quote do
      use Phoenix.LiveView

      unquote(html_helpers())
    end
  end

  def live_component do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers())
    end
  end

  def html do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers())
    end
  end

  defp html_helpers do
    quote do
      # Translation
      use Gettext, backend: JeopartyWeb.Gettext

      # HTML escaping functionality
      import Phoenix.HTML
      # Core UI components
      import JeopartyWeb.CoreComponents
      import JeopartyWeb.Navigation
      import JeopartyWeb.DataDisplay
      import JeopartyWeb.Gamepad

      # Common modules used in templates
      alias JeopartyWeb.Layouts
      alias Phoenix.LiveView.JS

      import JeopartyWeb, only: [public_url: 2]

      # Routes generation with the ~p sigil
      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: JeopartyWeb.Endpoint,
        router: JeopartyWeb.Router,
        statics: JeopartyWeb.static_paths()
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/live_view/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
