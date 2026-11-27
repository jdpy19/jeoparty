defmodule JeopartyWeb.PartyLive.CategoryProposalLive do
  use JeopartyWeb, :live_view

  alias Jeoparty.Parties
  alias Jeoparty.Parties.CategoryProposal

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    party = Parties.get_party_by_code(code)

    if party && Parties.member_for_user(party, socket.assigns.current_scope.user.id) &&
         not party.game_started && not party.game_armed do
      if connected?(socket), do: Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))

      {:ok,
       socket
       |> assign(:party, party)
       |> assign(:form, to_form(CategoryProposal.changeset(%CategoryProposal{}, %{})))}
    else
      {:ok, push_navigate(socket, to: ~p"/party")}
    end
  end

  @impl true
  def handle_event("submit", %{"category_proposal" => attrs}, socket) do
    case Parties.propose_category(socket.assigns.current_scope, socket.assigns.party, attrs) do
      {:ok, _proposal} ->
        {:noreply,
         socket
         |> put_flash(:info, "Category submitted!")
         |> push_navigate(to: ~p"/party/#{socket.assigns.party.code}/game")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, action: :insert))}

      {:error, _reason} ->
        {:noreply,
         socket
         |> put_flash(:error, "Category proposals are only available to lobby members.")
         |> push_navigate(to: ~p"/party")}
    end
  end

  @impl true
  def handle_info({:changed, _party_id}, socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code)

    if party && not party.game_started && not party.game_armed &&
         Parties.member_for_user(party, socket.assigns.current_scope.user.id) do
      {:noreply, assign(socket, :party, party)}
    else
      {:noreply, push_navigate(socket, to: ~p"/party")}
    end
  end

  def handle_info({:closed, _party_id}, socket),
    do: {:noreply, push_navigate(socket, to: ~p"/party")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} hide_navbar={true}>
      <main class="mx-auto max-w-lg px-4 py-8 sm:py-12">
        <.link
          navigate={~p"/party/#{@party.code}/game"}
          class="text-sm font-semibold text-primary hover:underline"
        >
          ← Back to lobby
        </.link>
        <h1 class="mt-6 text-3xl font-black tracking-tight">Propose a category</h1>
        <p class="mt-2 text-sm text-base-content/60">
          Share a Jeopardy category idea with your host.
        </p>
        <.form for={@form} id="category-proposal-form" phx-submit="submit" class="mt-6 space-y-4">
          <.input field={@form[:category]} type="textarea" label="Category" maxlength="200" required />
          <p class="text-sm text-base-content/55">Up to 200 characters</p>
          <.button id="submit-category-proposal" class="btn btn-primary w-full">Submit category</.button>
        </.form>
      </main>
    </Layouts.app>
    """
  end
end
