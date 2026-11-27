defmodule JeopartyWeb.PartyLive.Show do
  use JeopartyWeb, :live_view

  alias Jeoparty.Games
  alias Jeoparty.Parties
  alias JeopartyWeb.PartyLive.PartyComponents

  @qr_size 200

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="min-h-[calc(100vh-5rem)] bg-base-200/40 px-3 py-4 sm:px-6 sm:py-10">
        <div class="mx-auto max-w-6xl">
          <div class="mb-6">
            <div class="flex items-center justify-between">
              <.link navigate={~p"/party"} class="text-sm font-semibold text-primary hover:underline">← All parties</.link>
              <.link
                :if={@host?}
                id="party-settings-link"
                navigate={~p"/party/#{@party.code}/settings"}
                class="btn btn-ghost h-12 min-h-12 min-w-0 flex-1 max-w-[180px]"
              >
                <.icon name="hero-cog-6-tooth" class="size-5" /> Settings
              </.link>
            </div>
            <div class="mt-5 flex items-start justify-between gap-4 sm:gap-8">
              <div class="min-w-0 flex-1">
                <div class="min-w-0 flex-1">
                  <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">Party room</p>
                  <h1 class="mt-2 truncate text-3xl font-black tracking-tight sm:text-6xl">
                    {@party.name}
                  </h1>
                </div>
                <p class="mt-5 text-sm text-base-content/60 sm:text-base">
                  Share this code with your players:
                </p>
                <button
                  :if={@host?}
                  id="mobile-party-code-qr-trigger"
                  type="button"
                  phx-click="open_mobile_qr"
                  aria-label={"Show QR code for party #{@party.code}"}
                  class="mt-3 inline-flex max-w-full items-center gap-2 rounded-xl border border-primary/20 bg-primary/10 px-4 py-3 font-mono text-xl font-bold tracking-[0.2em] text-primary transition active:scale-[0.98] sm:hidden"
                >
                  {@party.code}
                  <.icon name="hero-qr-code" class="size-5 shrink-0" />
                </button>
                <div class="mt-3 hidden max-w-full items-center rounded-xl border border-primary/20 bg-primary/10 px-4 py-3 font-mono text-xl font-bold tracking-[0.2em] text-primary sm:inline-flex sm:px-5 sm:text-2xl sm:tracking-[0.3em]">
                  {@party.code}
                </div>
                <a
                  id="copy-party-invite-link"
                  href={@join_url}
                  phx-hook="CopyInviteLink"
                  phx-update="ignore"
                  class="mt-3 inline-flex min-h-11 items-center gap-2 rounded-xl px-3 text-sm font-semibold text-primary transition hover:bg-primary/10"
                  aria-label="Copy party invitation link"
                >
                  <.icon name="hero-clipboard-document" class="size-5 shrink-0" />
                  <span aria-live="polite">Copy link</span>
                </a>
              </div>
              <div
                id="party-qr"
                class="hidden rounded-xl bg-white p-3 shadow-sm ring-1 sm:block sm:[&_svg]:mx-auto sm:[&_svg]:block sm:[&_svg]:size-56"
                aria-label="QR code to join this party"
              >
                {raw(@qr_svg)}
              </div>
            </div>
            <button
              :if={@host? && @mobile_qr_open}
              id="mobile-party-qr-modal"
              type="button"
              phx-click="close_mobile_qr"
              aria-label="Close party QR code"
              class="fixed inset-0 z-50 grid h-[100dvh] w-screen place-items-center bg-base-content/85 p-5 sm:hidden"
            >
              <span class="block max-w-full rounded-3xl bg-white p-5 text-center shadow-2xl">
                <span class="block font-sans text-sm font-black uppercase tracking-[0.2em] text-slate-500">
                  Scan to join
                </span>
                <span class="mt-4 block [&_svg]:mx-auto [&_svg]:block [&_svg]:size-[min(78vw,22rem)]">
                  {raw(@qr_svg)}
                </span>
                <span class="mt-4 block font-mono text-xl font-black tracking-[0.2em] text-slate-900">
                  {@party.code}
                </span>
                <span class="mt-2 block font-sans text-sm text-slate-500">Tap to close</span>
              </span>
            </button>
          </div>

          <div
            id="host-layout"
            class="grid gap-5 lg:grid-cols-[minmax(0,1.1fr)_minmax(0,1.2fr)_minmax(0,1.1fr)] lg:items-start"
          >
            <PartyComponents.active_game_card
              :if={@host?}
              party={@party}
              queue_count={@queue_count}
              class="lg:col-span-3 lg:col-start-1 lg:row-start-1"
            />

            <PartyComponents.game_setup_card
              :if={@host?}
              party={@party}
              game_mode_form={@game_mode_form}
              game_mode_options={game_mode_options()}
              game_deck_form={@game_deck_form}
              deck_options={published_deck_options(@published_decks)}
              development_mode?={development_mode?()}
              class="lg:col-span-3 lg:col-start-1 lg:row-start-2"
            />

            <div
              :if={@current_member}
              class="card mb-8 min-w-0 overflow-hidden border border-primary/20 bg-primary/5"
            >
              <div class="card-body gap-4 p-4 sm:flex-row sm:items-end sm:justify-between sm:p-6">
                <div>
                  <h2 class="card-title">Your player name</h2>
                  <p class="text-sm text-base-content/60">
                    This is the name other players see in the room.
                  </p>
                </div>
                <.form
                  for={@username_form}
                  id="party-username-form"
                  phx-submit="update_username"
                  phx-change="validate_username"
                  class="flex w-full flex-col gap-3 sm:max-w-md sm:flex-row"
                >
                  <.input field={@username_form[:username]} type="text" required />
                  <.button id="party-username-button" class="btn btn-primary w-full sm:w-auto">
                    Save
                  </.button>
                </.form>
              </div>
            </div>

            <PartyComponents.game_queue_card
              party={@party}
              queue={@streams.game_queue}
              queue_count={@queue_count}
              class="order-2 lg:order-none lg:col-start-1 lg:row-start-3"
            />

            <PartyComponents.leaderboard_card
              winners={@streams.round_winners}
              class="order-3 lg:order-none lg:col-start-2 lg:row-start-3"
            />

            <PartyComponents.round_history_card
              rounds={@streams.round_history}
              class="order-4 lg:order-none lg:col-start-3 lg:row-start-3"
            />

            <PartyComponents.lobby_members_card
              members={@streams.members}
              member_count={@member_count}
              class="order-5 lg:order-none lg:col-start-2 lg:row-start-4"
            />

            <PartyComponents.category_proposals_card
              proposals={@streams.category_proposals}
              class="order-6 lg:order-none lg:col-start-3 lg:row-start-4"
            />
          </div>
        </div>
      </div>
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
        user_id = socket.assigns.current_scope.user.id
        host? = Parties.host?(party, user_id)
        current_member = Parties.member_for_user(party, user_id)

        cond do
          current_member ->
            {:ok, push_navigate(socket, to: ~p"/party/#{party.code}/game")}

          host? ->
            socket = subscribe_to_party(socket, party)

            join_url =
              public_url(
                ~p"/party/#{party.code}/join?party_code=#{party.code}",
                url(~p"/party/#{party.code}/join?party_code=#{party.code}")
              )

            {:ok,
             socket
             |> assign(:party, party)
             |> assign(:host?, host?)
             |> assign(:current_member, current_member)
             |> assign(:join_url, join_url)
             |> assign(:qr_svg, qr_svg(join_url))
             |> refresh_party()}

          true ->
            {:ok, push_navigate(socket, to: ~p"/party/#{party.code}/join")}
        end
    end
  end

  defp subscribe_to_party(socket, party) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))
    socket
  end

  defp qr_svg(join_url) do
    join_url
    |> QRCodeEx.encode()
    |> QRCodeEx.svg(width: @qr_size)
    |> String.replace(
      "<svg ",
      ~s(<svg viewBox="0 0 #{@qr_size} #{@qr_size}" preserveAspectRatio="xMidYMid meet" ),
      global: false
    )
  end

  @impl true
  def handle_info({:changed, _party_id}, socket), do: {:noreply, refresh_party(socket)}

  def handle_info({:closed, _party_id}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "The host closed the party.")
     |> push_navigate(to: ~p"/")}
  end

  @impl true
  def handle_event("enqueue_game", %{"game" => %{"game_mode" => game_mode}}, socket) do
    case Parties.enqueue_game(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           game_mode
         ) do
      {:ok, _party} -> {:noreply, refresh_party(socket)}
      _ -> {:noreply, put_flash(socket, :error, "That game could not be queued.")}
    end
  end

  def handle_event("remove_queued_game", %{"index" => index}, socket) do
    with {index, ""} <- Integer.parse(index),
         {:ok, _party} <-
           Parties.remove_queued_game(
             socket.assigns.party,
             socket.assigns.current_scope.user.id,
             index
           ) do
      {:noreply, refresh_party(socket)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("open_game_screen", _params, socket) do
    {:noreply, open_game_screen(socket)}
  end

  def handle_event("prepare_next_game", _params, socket) do
    case Parties.prepare_next_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} -> {:noreply, refresh_party(socket)}
      {:error, :not_available} -> {:noreply, put_flash(socket, :error, prepare_error(socket))}
      _ -> {:noreply, put_flash(socket, :error, "The next queued game could not be prepared.")}
    end
  end

  def handle_event("cancel_game", _params, socket) do
    case Parties.cancel_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} -> {:noreply, refresh_party(socket)}
      _ -> {:noreply, put_flash(socket, :error, "The current game could not be canceled.")}
    end
  end

  def handle_event("skip_to_next_game", _params, socket) do
    case Parties.skip_to_next_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} -> {:noreply, refresh_party(socket)}
      {:error, :not_available} -> {:noreply, put_flash(socket, :error, prepare_error(socket))}
      _ -> {:noreply, put_flash(socket, :error, "There is no queued game to skip to.")}
    end
  end

  def handle_event("select_deck", %{"game_deck" => %{"deck_id" => deck_id}}, socket) do
    case Integer.parse(deck_id) do
      {deck_id, ""} ->
        case Games.select_deck(
               socket.assigns.party,
               socket.assigns.current_scope.user.id,
               deck_id
             ) do
          {:ok, _party} ->
            {:noreply, refresh_party(socket) |> put_flash(:info, "Jeopardy deck selected.")}

          _ ->
            {:noreply, put_flash(socket, :error, "That deck is not available.")}
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("enter_test_mode", _params, socket) do
    case Parties.start_game(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           "test_mode"
         ) do
      {:ok, party} ->
        {:noreply, push_navigate(socket, to: ~p"/party/#{party.code}/game")}

      _ ->
        {:noreply,
         put_flash(socket, :error, "Test Mode is only available before a round starts.")}
    end
  end

  def handle_event("open_mobile_qr", _params, socket) do
    if socket.assigns.host? do
      {:noreply, assign(socket, :mobile_qr_open, true)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("close_mobile_qr", _params, socket) do
    {:noreply, assign(socket, :mobile_qr_open, false)}
  end

  def handle_event("end_round", _params, socket) do
    case Parties.end_round(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} ->
        {:noreply, refresh_party(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "Only the host can end the round.")}
    end
  end

  def handle_event("select_game_mode", %{"game" => %{"game_mode" => game_mode}}, socket) do
    {:noreply, assign(socket, :game_mode_form, to_form(%{"game_mode" => game_mode}, as: :game))}
  end

  def handle_event("validate_username", %{"player" => params}, socket) do
    changeset =
      Parties.change_member_username(
        socket.assigns.party,
        socket.assigns.current_scope.user.id,
        params
      )
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :username_form, to_form(changeset, as: :player))}
  end

  def handle_event("update_username", %{"player" => params}, socket) do
    case Parties.update_member_username(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           params
         ) do
      {:ok, _member} ->
        {:noreply,
         socket
         |> put_flash(:info, "Your player name was updated.")
         |> refresh_party()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :username_form, to_form(changeset, as: :player))}

      _ ->
        {:noreply, put_flash(socket, :error, "We could not update your player name.")}
    end
  end

  @impl true
  def handle_event("click", %{"member-id" => member_id}, socket) do
    case Integer.parse(member_id) do
      {_, ""} -> click(socket)
      _ -> {:noreply, socket}
    end
  end

  def handle_event("kick", %{"member-id" => member_id}, socket) do
    case Integer.parse(member_id) do
      {member_id, ""} ->
        case Parties.kick_member(
               socket.assigns.party,
               socket.assigns.current_scope.user.id,
               member_id
             ) do
          :ok -> {:noreply, put_flash(socket, :info, "Player kicked and banned from this party.")}
          _ -> {:noreply, socket}
        end

      _ ->
        {:noreply, socket}
    end
  end

  defp click(socket) do
    case Parties.increment_click(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _member} -> {:noreply, socket}
      {:error, _} -> {:noreply, socket}
    end
  end

  defp open_game_screen(socket) do
    party = socket.assigns.party

    cond do
      party.game_started or party.game_armed ->
        push_navigate(socket, to: ~p"/party/#{party.code}/game")

      party.game_queue != [] ->
        prepare_queued_game(socket)

      true ->
        start_selected_game(socket)
    end
  end

  defp prepare_queued_game(socket) do
    case Parties.prepare_next_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, prepared_party} -> push_navigate(socket, to: ~p"/party/#{prepared_party.code}/game")
      {:error, :not_available} -> put_flash(socket, :error, prepare_error(socket))
      _ -> put_flash(socket, :error, "The next queued game could not be prepared.")
    end
  end

  defp start_selected_game(socket) do
    case Parties.start_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, started_party} -> push_navigate(socket, to: ~p"/party/#{started_party.code}/game")
      _ -> put_flash(socket, :error, "Choose a game before getting started.")
    end
  end

  defp refresh_party(socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code)
    members = Parties.list_members(party)
    current_member = Parties.member_for_user(party, socket.assigns.current_scope.user.id)
    first_click = Parties.first_click(party)

    socket
    |> assign(:party, party)
    |> assign(:host?, Parties.host?(party, socket.assigns.current_scope.user.id))
    |> assign_new(:mobile_qr_open, fn -> false end)
    |> assign(:current_member, current_member)
    |> assign(:username_form, username_form(current_member))
    |> assign(:member_count, length(members))
    |> assign(:queue_count, length(party.game_queue))
    |> assign(:first_click, first_click)
    |> assign(:game_mode_form, to_form(%{"game_mode" => party.game_mode}, as: :game))
    |> assign(:published_decks, Games.list_published_decks(socket.assigns.current_scope))
    |> assign(
      :game_deck_form,
      to_form(%{"deck_id" => to_string(party.game_deck_id || "")}, as: :game_deck)
    )
    |> stream(:round_winners, Parties.list_winner_leaderboard(party), reset: true)
    |> stream(:round_history, Parties.list_round_history(party), reset: true)
    |> stream(:members, members, reset: true)
    |> stream(:category_proposals, Parties.list_category_proposals(party), reset: true)
    |> stream(:game_queue, queue_entries(party.game_queue), reset: true)
  end

  defp game_mode_options do
    Enum.map(Parties.game_modes(), fn mode -> {Parties.game_mode_label(mode), mode} end)
  end

  defp published_deck_options(decks) do
    [{"Choose a published deck", ""} | Enum.map(decks, &{&1.name, to_string(&1.id)})]
  end

  defp queue_entries(queue) do
    queue
    |> Enum.with_index()
    |> Enum.map(fn {mode, index} ->
      %{id: "queue-#{index}", mode: mode, index: index, position: index + 1}
    end)
  end

  defp prepare_error(%{assigns: %{party: %{game_queue: ["jeopardy" | _]}}}),
    do: "Select a published Jeopardy deck first."

  defp prepare_error(_socket), do: "The next queued game is not available."

  defp development_mode?, do: Application.get_env(:jeoparty, :dev_routes, false)

  defp username_form(nil), do: to_form(%{"username" => ""}, as: :player)

  defp username_form(member),
    do: to_form(%{"username" => member.username}, as: :player)
end
