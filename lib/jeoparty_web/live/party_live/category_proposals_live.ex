defmodule JeopartyWeb.PartyLive.CategoryProposalsLive do
  use JeopartyWeb, :live_view

  alias Jeoparty.Games
  alias Jeoparty.Games.DeckGenerator
  alias Jeoparty.Parties
  alias JeopartyWeb.PartyLive.PartyComponents

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    party = Parties.get_party_by_code(code)

    if party do
      mount_party(socket, party)
    else
      {:ok,
       socket
       |> put_flash(:error, "That party no longer exists.")
       |> push_navigate(to: ~p"/party")}
    end
  end

  defp mount_party(socket, party) do
    if Parties.host?(party, socket.assigns.current_scope.user.id) do
      if connected?(socket), do: Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))

      {:ok,
       socket
       |> assign(
         party: party,
         generating: false,
         generated_deck: nil,
         generation_available: DeckGenerator.configured?()
       )
       |> refresh_proposals(party)}
    else
      {:ok,
       socket
       |> put_flash(:error, "Only the host can view proposed categories.")
       |> push_navigate(to: ~p"/party/#{party.code}/game")}
    end
  end

  @impl true
  def handle_info({:changed, _party_id}, socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code) || socket.assigns.party
    {:noreply, socket |> assign(:party, party) |> refresh_proposals(party)}
  end

  def handle_info({:closed, _party_id}, socket) do
    {:noreply,
     socket |> put_flash(:info, "The party was closed.") |> push_navigate(to: ~p"/party")}
  end

  @impl true
  def handle_event("generate_deck", _, %{assigns: %{generating: true}} = socket),
    do: {:noreply, socket}

  def handle_event("generate_deck", _, socket) do
    scope = socket.assigns.current_scope
    code = socket.assigns.party.code

    {:noreply,
     socket
     |> assign(:generating, true)
     |> start_async(:generate_deck, fn -> DeckGenerator.generate(scope, code) end)}
  end

  def handle_event(
        "use_generated_deck",
        _,
        %{assigns: %{generated_deck: %{id: deck_id}}} = socket
      ) do
    case Games.select_deck(socket.assigns.party, socket.assigns.current_scope.user.id, deck_id) do
      {:ok, party} ->
        {:noreply,
         socket
         |> assign(:party, party)
         |> put_flash(:info, "Jeopardy deck selected for this party.")}

      {:error, :round_in_progress} ->
        {:noreply, put_flash(socket, :error, "Finish the current game before changing the deck.")}

      _ ->
        {:noreply, put_flash(socket, :error, "This deck could not be selected.")}
    end
  end

  def handle_event("use_generated_deck", _, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:generate_deck, {:ok, {:ok, deck}}, socket) do
    {:noreply,
     socket
     |> assign(generating: false, generated_deck: deck)
     |> refresh_proposals(socket.assigns.party)
     |> put_flash(:info, "Deck generated and ready to play.")}
  end

  def handle_async(:generate_deck, {:ok, {:error, reason}}, socket) do
    {:noreply,
     socket |> assign(:generating, false) |> put_flash(:error, generation_error(reason))}
  end

  def handle_async(:generate_deck, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:generating, false)
     |> put_flash(:error, "Deck generation failed. Please try again.")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <main class="min-h-[calc(100vh-5rem)] bg-base-200/40 px-3 py-6 sm:px-6 sm:py-12">
        <div class="mx-auto max-w-3xl">
          <.link
            id="back-to-party-settings"
            navigate={~p"/party/#{@party.code}/settings"}
            class="text-sm font-semibold text-primary hover:underline"
          >
            ← Back to settings
          </.link>
          <.generation_panel
            generating={@generating}
            available={@generation_available}
            proposal_count={@proposal_count}
            deck={@generated_deck}
            party={@party}
          />
          <PartyComponents.category_proposals_card
            proposals={@streams.category_proposals}
            class="mt-8"
          />
        </div>
      </main>
    </Layouts.app>
    """
  end

  attr :generating, :boolean, required: true
  attr :available, :boolean, required: true
  attr :proposal_count, :integer, required: true
  attr :deck, :any, default: nil
  attr :party, :map, required: true

  defp generation_panel(assigns) do
    ~H"""
    <section
      id="generate-deck-panel"
      class="mt-6 space-y-4 rounded-2xl border border-primary/25 bg-primary/5 p-5 sm:p-6"
    >
      <div>
        <h1 class="text-2xl font-black tracking-tight">Generate a Jeopardy deck</h1>
        <p class="mt-1 text-sm text-base-content/65">
          Turn unused player proposals into six categories, 36 clues, and a final clue. Any gaps are filled automatically. Used proposals are removed from future decks.
        </p>
      </div>
      <button
        id="generate-proposed-deck"
        type="button"
        phx-click="generate_deck"
        disabled={@generating or not @available or @proposal_count == 0}
        class="btn btn-primary w-full sm:w-auto"
      >
        <span :if={@generating} class="loading loading-spinner loading-sm" aria-hidden="true"></span>
        <.icon :if={not @generating} name="hero-sparkles" class="size-5" />
        {if @generating, do: "Generating deck…", else: "Generate deck"}
      </button>
      <p :if={@generating} role="status" class="text-sm text-base-content/65">
        Writing and validating the clues. This may take a minute or two.
      </p>
      <p :if={not @available} class="text-sm text-base-content/65">
        Set OPENAI_API_KEY on the server to enable generation.
      </p>
      <p :if={@proposal_count == 0} class="text-sm text-base-content/65">
        No unused category proposals. Ask players for more topics.
      </p>
      <.generated_deck :if={@deck} deck={@deck} party={@party} />
    </section>
    """
  end

  attr :deck, :map, required: true
  attr :party, :map, required: true

  defp generated_deck(assigns) do
    ~H"""
    <div id="generated-deck" class="space-y-3 rounded-xl border border-success/30 bg-base-100 p-4">
      <div class="flex items-center gap-2 text-success">
        <.icon name="hero-check-circle" class="size-5" />
        <span class="text-sm font-bold">Ready to play</span>
      </div>
      <h2 class="text-xl font-bold">{@deck.name}</h2>
      <p class="text-sm text-base-content/65">
        36 clues plus a final clue. Review the generated answers for factual accuracy before playing.
      </p>
      <div class="flex flex-wrap gap-2">
        <.link id="review-generated-deck" navigate={~p"/decks/#{@deck.id}"} class="btn btn-outline">Review deck</.link>
        <button
          :if={@party.game_deck_id != @deck.id}
          id="use-generated-deck"
          type="button"
          phx-click="use_generated_deck"
          disabled={@party.game_started or @party.game_armed}
          class="btn btn-primary"
        >Use in this party</button>
        <span
          :if={@party.game_deck_id == @deck.id}
          id="generated-deck-selected"
          class="inline-flex items-center gap-2 text-sm font-bold text-success"
        ><.icon name="hero-check" class="size-5" /> Selected for this party</span>
      </div>
    </div>
    """
  end

  defp refresh_proposals(socket, party) do
    proposals = Parties.list_category_proposals(party)

    socket
    |> assign(:proposal_count, length(proposals))
    |> stream(:category_proposals, proposals, reset: true)
  end

  defp generation_error(:missing_api_key),
    do: "Set OPENAI_API_KEY on the server to generate a deck."

  defp generation_error(:no_proposals), do: "At least one proposed category is required."

  defp generation_error(:proposals_changed),
    do:
      "Some categories have already been used by another generated deck. Please try again with the remaining proposals."

  defp generation_error(:api_credentials),
    do: "OpenAI rejected the API credentials. Check the configured API key."

  defp generation_error(:rate_limited),
    do: "OpenAI is rate limited or out of quota. Try again later."

  defp generation_error(:invalid_deck),
    do: "The generated deck did not pass validation. No deck was saved. Please try again."

  defp generation_error(:incomplete_response),
    do: "OpenAI did not finish the deck. No deck was saved. Please try again."

  defp generation_error(_), do: "Deck generation failed. Please try again."
end
