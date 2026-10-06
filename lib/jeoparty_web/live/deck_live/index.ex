defmodule JeopartyWeb.DeckLive.Index do
  use JeopartyWeb, :live_view

  alias Jeoparty.Games

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto min-h-[calc(100vh-5rem)] max-w-6xl px-5 py-10 sm:px-8">
        <div class="flex flex-col justify-between gap-5 sm:flex-row sm:items-end">
          <div>
            <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">Jeopardy studio</p>
            <h1 class="mt-2 text-4xl font-black tracking-tight">Your decks</h1>
            <p class="mt-2 max-w-xl text-base-content/60">
              Build a board once, then bring it into any party.
            </p>
          </div>
          <.link id="new-deck-button" navigate={~p"/decks/new"} class="btn btn-primary">
            <.icon name="hero-plus" class="size-5" /> New deck
          </.link>
        </div>

        <div id="decks" class="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          <div
            :if={@decks == []}
            class="rounded-2xl border border-dashed border-base-300 p-8 text-sm text-base-content/55 sm:col-span-2 lg:col-span-3"
          >
            No decks yet. Start with a blank six-by-six board.
          </div>
          <.link
            :for={deck <- @decks}
            navigate={~p"/decks/#{deck.id}"}
            id={"deck-#{deck.id}"}
            class="group block transition hover:-translate-y-0.5"
          >
            <.card
              variant="elevated"
              class="transition group-hover:border-primary/40 group-hover:shadow-lg"
            >
              <div class="flex items-start justify-between gap-3">
                <h2 class="text-xl font-bold group-hover:text-primary">{deck.name}</h2>
                <.badge variant={status_variant(deck.status)}>
                  {deck.status}
                </.badge>
              </div>
              <p class="mt-8 text-sm text-base-content/50">
                Updated {Calendar.strftime(deck.updated_at, "%b %-d, %Y")}
              </p>
            </.card>
          </.link>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :decks, Games.list_decks(socket.assigns.current_scope))}
  end

  defp status_variant("published"), do: "success"
  defp status_variant(_status), do: "neutral"
end
