defmodule JeopartyWeb.PartyLive.Settings do
  use JeopartyWeb, :live_view

  alias Jeoparty.Parties
  alias JeopartyWeb.PartyLive.PartyComponents

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <main class="min-h-[calc(100vh-5rem)] bg-base-200/40 px-3 py-6 sm:px-6 sm:py-12">
        <div class="mx-auto max-w-3xl">
          <.link
            id="back-to-party"
            navigate={~p"/party/#{@party.code}"}
            class="text-sm font-semibold text-primary hover:underline"
          >
            ← Back to party
          </.link>

          <div class="mt-6">
            <p class="text-xs font-black uppercase tracking-[0.2em] text-primary">Host settings</p>
            <h1 class="mt-2 text-3xl font-black tracking-tight sm:text-5xl">Game setup</h1>
          </div>

          <.link
            id="category-proposals-link"
            navigate={~p"/party/#{@party.code}/settings/categories"}
            class="mt-8 flex items-center justify-between gap-4 rounded-xl border border-base-300 bg-base-100 p-4 font-semibold shadow-sm transition hover:border-primary/40 hover:bg-primary/5 sm:p-5"
          >
            Proposed categories <.icon name="hero-arrow-right" class="size-5 text-primary" />
          </.link>

          <PartyComponents.party_roster
            members={@streams.members}
            member_count={@member_count}
            host?={true}
            current_user_id={@current_scope.user.id}
            class="mt-5"
          />

          <PartyComponents.banned_roster
            members={@streams.banned_members}
            member_count={@banned_member_count}
            class="mt-5"
          />

          <.card id="click-race-settings" variant="elevated" class="mt-5">
            <h2 class="text-xl font-black">Click race</h2>
            <p class="mt-1 text-sm text-base-content/55">
              The first player to reach this target wins the round.
            </p>
            <.form
              for={@settings_form}
              id="game-settings-form"
              phx-submit="save_settings"
              class="mt-5 flex flex-col gap-3 sm:flex-row sm:items-end"
            >
              <.input
                field={@settings_form[:click_race_target]}
                type="number"
                min="1"
                max="10000"
                label="Clicks to win"
                disabled={@party.game_started}
              />
              <.button
                id="save-game-settings"
                class="btn btn-primary sm:mb-2"
                disabled={@party.game_started}
              >
                Save
              </.button>
            </.form>
          </.card>
        </div>
      </main>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    case Parties.get_party_by_code(code) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That party no longer exists.")
         |> push_navigate(to: ~p"/party")}

      party ->
        mount_party(socket, party)
    end
  end

  defp mount_party(socket, party) do
    if Parties.host?(party, socket.assigns.current_scope.user.id) do
      subscribe_to_party(socket, party)
      {:ok, socket |> assign(:party, party) |> refresh_settings()}
    else
      {:ok,
       socket
       |> put_flash(:error, "Only the host can change game settings.")
       |> push_navigate(to: ~p"/party/#{party.code}")}
    end
  end

  defp subscribe_to_party(socket, party) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))
  end

  @impl true
  def handle_info({:changed, _party_id}, socket), do: {:noreply, refresh_settings(socket)}

  def handle_info({:closed, _party_id}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "The party was closed.")
     |> push_navigate(to: ~p"/")}
  end

  @impl true
  def handle_event("save_settings", %{"party" => params}, socket) do
    case Parties.update_game_settings(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           params
         ) do
      {:ok, party} ->
        {:noreply,
         socket
         |> assign(:party, party)
         |> put_flash(:info, "Game settings saved.")
         |> refresh_settings()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :settings_form, to_form(changeset, as: :party))}

      _ ->
        {:noreply, put_flash(socket, :error, "Game settings could not be saved.")}
    end
  end

  def handle_event("kick", %{"member-id" => member_id}, socket) do
    with {member_id, ""} <- Integer.parse(member_id),
         :ok <-
           Parties.kick_member(
             socket.assigns.party,
             socket.assigns.current_scope.user.id,
             member_id
           ) do
      {:noreply,
       socket
       |> refresh_settings()
       |> put_flash(:info, "Player kicked and banned from this party.")}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("unban", %{"member-id" => member_id}, socket) do
    with {member_id, ""} <- Integer.parse(member_id),
         :ok <-
           Parties.unban_member(
             socket.assigns.party,
             socket.assigns.current_scope.user.id,
             member_id
           ) do
      {:noreply,
       socket
       |> refresh_settings()
       |> put_flash(:info, "Player unbanned. They can join the party again.")}
    else
      _ -> {:noreply, socket}
    end
  end

  defp refresh_settings(socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code)
    members = Parties.list_members(party)
    banned_members = Parties.list_banned_members(party)

    socket
    |> assign(:party, party)
    |> assign(:member_count, length(members))
    |> assign(:banned_member_count, length(banned_members))
    |> assign(:settings_form, to_form(Parties.change_game_settings(party), as: :party))
    |> stream(:members, members, reset: true)
    |> stream(:banned_members, banned_members, reset: true)
  end
end
