defmodule JeopartyWeb.Navigation do
  @moduledoc """
  Components that establish application navigation and page location.

  Keep application chrome here; feature-specific actions belong with their
  feature components.
  """
  use Phoenix.Component

  import JeopartyWeb.CoreComponents, only: [icon: 1]
  alias Phoenix.LiveView.JS

  use Phoenix.VerifiedRoutes,
    endpoint: JeopartyWeb.Endpoint,
    router: JeopartyWeb.Router,
    statics: JeopartyWeb.static_paths()

  attr :id, :string, default: "app-navbar"
  attr :current_scope, :map, default: nil
  attr :rest, :global

  def navbar(assigns) do
    ~H"""
    <header
      id={@id}
      class="sticky top-0 z-30 border-b border-base-300/70 bg-base-100/85 backdrop-blur-xl"
      {@rest}
    >
      <div class="mx-auto flex min-h-16 max-w-7xl items-center px-5 sm:px-8">
        <div class="flex-1">
          <.link navigate={~p"/"} class="group flex items-center gap-3">
            <span class="grid size-10 place-items-center rounded-xl bg-primary text-primary-content shadow-lg shadow-primary/20 transition-transform group-hover:rotate-3">
              <.icon name="hero-bolt" class="size-5" />
            </span>
            <span>
              <span class="block text-base font-black tracking-tight">JEOPARTY</span>
              <span class="hidden text-[10px] font-bold uppercase tracking-[0.22em] text-base-content/45 sm:block">
                Quiz night, upgraded
              </span>
            </span>
          </.link>
        </div>

        <nav class="hidden items-center gap-1 md:flex" aria-label="Main navigation">
          <.nav_link navigate={~p"/party"}>Party room</.nav_link>
          <.nav_link :if={@current_scope} navigate={~p"/decks"}>Deck studio</.nav_link>
          <.nav_link :if={@current_scope} navigate={~p"/users/settings"}>Settings</.nav_link>
        </nav>

        <div class="flex items-center gap-2">
          <.theme_toggle />
          <.account_navigation current_scope={@current_scope} />
        </div>
      </div>
    </header>
    """
  end

  attr :navigate, :string, required: true
  attr :rest, :global
  slot :inner_block, required: true

  defp nav_link(assigns) do
    ~H"""
    <.link
      navigate={@navigate}
      class="rounded-lg px-4 py-2 text-sm font-semibold text-base-content/65 transition hover:bg-base-200 hover:text-base-content"
      {@rest}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end

  attr :current_scope, :map, default: nil
  attr :rest, :global

  defp account_navigation(assigns) do
    ~H"""
    <div class="flex items-center gap-2" {@rest}>
      <%= if @current_scope do %>
        <div class="hidden items-center gap-3 border-l border-base-300 pl-4 sm:flex">
          <p class="max-w-40 truncate text-xs font-semibold">{@current_scope.user.email}</p>
          <.link
            href={~p"/users/log-out"}
            method="delete"
            class="rounded-lg px-3 py-2 text-sm font-semibold transition hover:bg-base-200"
          >
            Log out
          </.link>
        </div>
        <.link
          href={~p"/users/log-out"}
          method="delete"
          class="rounded-lg p-2 transition hover:bg-base-200 sm:hidden"
          aria-label="Log out"
        >
          <.icon name="hero-arrow-right-start-on-rectangle" class="size-5" />
        </.link>
      <% else %>
        <.link
          navigate={~p"/users/log-in"}
          class="rounded-lg bg-primary px-3 py-2 text-sm font-bold text-primary-content transition hover:brightness-110"
        >
          Get into the party
        </.link>
      <% end %>
    </div>
    """
  end

  attr :id, :string, default: "theme-toggle"
  attr :rest, :global

  def theme_toggle(assigns) do
    ~H"""
    <div
      id={@id}
      class="relative flex items-center rounded-full border-2 border-base-300 bg-base-300"
      role="group"
      aria-label="Color theme"
      {@rest}
    >
      <div class="absolute left-0 h-full w-1/3 rounded-full border border-base-200 bg-base-100 brightness-200 transition-[left] [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0" />
      <.theme_button theme="system" label="Use system theme" icon="hero-computer-desktop-micro" />
      <.theme_button theme="light" label="Use light theme" icon="hero-sun-micro" />
      <.theme_button theme="dark" label="Use dark theme" icon="hero-moon-micro" />
    </div>
    """
  end

  attr :theme, :string, values: ~w(system light dark), required: true
  attr :label, :string, required: true
  attr :icon, :string, required: true
  attr :rest, :global

  defp theme_button(assigns) do
    ~H"""
    <button
      type="button"
      class="z-10 flex w-1/3 cursor-pointer p-2"
      phx-click={JS.dispatch("phx:set-theme")}
      data-phx-theme={@theme}
      aria-label={@label}
      {@rest}
    >
      <.icon name={@icon} class="size-4 opacity-75 transition-opacity hover:opacity-100" />
    </button>
    """
  end

  attr :id, :string, required: true
  attr :items, :list, required: true
  attr :rest, :global

  def breadcrumbs(assigns) do
    ~H"""
    <nav id={@id} aria-label="Breadcrumb" {@rest}>
      <ol class="flex flex-wrap items-center gap-2 text-sm text-base-content/60">
        <li :for={{item, index} <- Enum.with_index(@items)} class="flex items-center gap-2">
          <span :if={index > 0} aria-hidden="true">/</span>
          <.link :if={item[:navigate]} navigate={item.navigate} class="transition hover:text-primary">
            {item.label}
          </.link>
          <span
            :if={is_nil(item[:navigate])}
            aria-current="page"
            class="font-semibold text-base-content"
          >
            {item.label}
          </span>
        </li>
      </ol>
    </nav>
    """
  end

  attr :id, :string, default: "app-footer"
  attr :rest, :global
  slot :inner_block

  def footer(assigns) do
    ~H"""
    <footer id={@id} class="border-t border-base-300 px-6 py-8 text-sm text-base-content/60" {@rest}>
      {render_slot(@inner_block)}
    </footer>
    """
  end
end
