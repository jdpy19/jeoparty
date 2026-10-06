defmodule JeopartyWeb.Layouts do
  @moduledoc "Application shell and shared page layouts."
  use JeopartyWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  def versioned_asset_path(path, relative_path) do
    if Application.get_env(:jeoparty, :dev_routes, false) do
      dev_asset_path(path, relative_path)
    else
      path
    end
  end

  defp dev_asset_path(path, relative_path) do
    asset_path = Path.join([to_string(:code.priv_dir(:jeoparty)), "static", relative_path])

    case File.stat(asset_path) do
      {:ok, stat} ->
        version = :calendar.datetime_to_gregorian_seconds(stat.mtime)
        "#{path}?v=#{version}-#{stat.size}"

      {:error, _reason} ->
        path
    end
  end

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :hide_navbar, :boolean, default: false, doc: "hide the app navbar for focused experiences"
  attr :rest, :global

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <.navbar :if={not @hide_navbar} current_scope={@current_scope} />

    <main {@rest}>{render_slot(@inner_block)}</main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"
  attr :rest, :global

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite" {@rest}>
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
