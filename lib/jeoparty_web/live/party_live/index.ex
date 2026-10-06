defmodule JeopartyWeb.PartyLive.Index do
  use JeopartyWeb, :live_view

  alias Jeoparty.Parties

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="min-h-[calc(100vh-5rem)] bg-base-200/40">
        <div class="mx-auto grid max-w-6xl gap-8 px-6 py-12 lg:grid-cols-[1.2fr_.8fr] lg:py-20">
          <section class="flex flex-col justify-center">
            <div class="mb-6 inline-flex w-fit items-center gap-2 rounded-full border border-primary/20 bg-primary/10 px-3 py-1 text-xs font-semibold uppercase tracking-[0.2em] text-primary">
              <span class="h-2 w-2 rounded-full bg-primary"></span> Live game room
            </div>
            <h1 class="max-w-2xl text-5xl font-black tracking-tight text-base-content sm:text-7xl">
              Bring your <span class="text-primary">crew.</span>
            </h1>
            <p class="mt-6 max-w-xl text-lg leading-8 text-base-content/65">
              Create a room, share the code, and get everyone on the same board. The game board comes next — for now, let’s get the party together.
            </p>
            <div class="mt-8 flex flex-wrap gap-3 text-sm text-base-content/60">
              <span class="rounded-full bg-base-100 px-4 py-2 shadow-sm">⚡ Live roster</span>
              <span class="rounded-full bg-base-100 px-4 py-2 shadow-sm">🎯 Fast join</span>
              <span class="rounded-full bg-base-100 px-4 py-2 shadow-sm">🔒 Magic-link sign in</span>
            </div>
          </section>

          <section
            :if={@active_party}
            class="card border border-primary/30 bg-primary/10 shadow-xl shadow-primary/5 lg:col-span-2"
          >
            <div class="card-body flex flex-col items-start justify-between gap-5 p-6 sm:flex-row sm:items-center sm:p-8">
              <div>
                <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">
                  Your active party
                </p>
                <h2 class="mt-2 text-2xl font-black">{@active_party.name}</h2>
                <p class="mt-1 font-mono text-sm tracking-[0.2em] text-base-content/55">
                  {@active_party.code}
                </p>
              </div>
              <div class="flex w-full flex-col gap-2 sm:w-auto sm:flex-row">
                <button
                  id="leave-active-party-button"
                  type="button"
                  phx-click="leave_party"
                  data-confirm={leave_confirmation(@active_party, @current_scope.user.id)}
                  class="btn btn-ghost btn-lg text-error"
                >
                  <.icon name="hero-arrow-left-start-on-rectangle" class="size-5" />
                  {leave_label(@active_party, @current_scope.user.id)}
                </button>
                <.link
                  navigate={active_party_path(@active_party, @current_scope.user.id)}
                  class="btn btn-primary btn-lg"
                >
                  Rejoin room <.icon name="hero-arrow-right" class="size-5" />
                </.link>
              </div>
            </div>
          </section>

          <section
            :if={is_nil(@active_party)}
            class="card border border-base-300 bg-base-100 shadow-xl shadow-primary/5"
          >
            <div class="card-body gap-8 p-6 sm:p-8">
              <div>
                <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">Start a room</p>
                <h2 class="mt-2 text-2xl font-bold">Host a Jeoparty</h2>
                <p class="mt-1 text-sm text-base-content/60">
                  Choose the name your players will see.
                </p>
              </div>
              <.form
                for={@create_form}
                id="create-party-form"
                phx-submit="create_party"
                class="space-y-4"
              >
                <.input
                  field={@create_form[:name]}
                  type="text"
                  label="Party name"
                  placeholder="Friday night trivia"
                  required
                />
                <.button
                  id="create-party-button"
                  class="btn btn-primary w-full"
                  phx-disable-with="Creating room..."
                >
                  Create party <.icon name="hero-arrow-right" class="size-4" />
                </.button>
              </.form>

              <div class="divider my-0 text-xs uppercase tracking-widest text-base-content/35">
                or join one
              </div>

              <.form for={@join_form} id="join-party-form" phx-submit="join_party" class="space-y-4">
                <.input
                  field={@join_form[:code]}
                  type="text"
                  label="Party code"
                  placeholder="ABC123"
                  required
                />
                <.input
                  field={@join_form[:username]}
                  type="text"
                  label="Your player name"
                  placeholder="Your name on the board"
                  required
                />
                <.button
                  id="join-party-button"
                  class="btn btn-outline w-full"
                  phx-disable-with="Joining room..."
                >
                  Join party <.icon name="hero-user-plus" class="size-4" />
                </.button>
              </.form>
            </div>
          </section>

          <section class="mt-8 lg:col-span-2">
            <div class="mb-4 flex items-end justify-between gap-4">
              <div>
                <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">Your rooms</p>
                <h2 class="mt-1 text-2xl font-black tracking-tight">Jump back in</h2>
              </div>
              <span class="text-sm text-base-content/50">{@party_count} total</span>
            </div>
            <div id="my-parties" class="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
              <div
                :if={@my_parties == []}
                class="rounded-xl border border-dashed border-base-300 bg-base-100 p-6 text-sm text-base-content/55 sm:col-span-2 lg:col-span-3"
              >
                Your hosted and joined parties will appear here.
              </div>
              <.link
                :for={party <- @my_parties}
                navigate={~p"/party/#{party.code}"}
                class="group rounded-xl border border-base-300 bg-base-100 p-5 shadow-sm transition hover:-translate-y-0.5 hover:border-primary/40 hover:shadow-lg hover:shadow-primary/5"
              >
                <div class="flex items-start justify-between gap-3">
                  <div>
                    <h3 class="font-bold group-hover:text-primary">{party.name}</h3>
                    <p class="mt-1 font-mono text-xs tracking-[0.2em] text-base-content/45">
                      {party.code}
                    </p>
                  </div>
                  <.icon
                    name="hero-arrow-up-right"
                    class="size-5 text-base-content/35 transition group-hover:text-primary"
                  />
                </div>
                <p class="mt-5 text-xs font-semibold uppercase tracking-widest text-base-content/45">
                  {party_role_label(party, @current_scope.user.id)}
                </p>
              </.link>
            </div>
          </section>

          <section class="mt-2 lg:col-span-2">
            <div class="mb-4">
              <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">Past parties</p>
              <h2 class="mt-1 text-2xl font-black tracking-tight">Your history</h2>
            </div>
            <div
              id="party-history"
              phx-update="stream"
              class="grid gap-3 sm:grid-cols-2 lg:grid-cols-3"
            >
              <div
                id="party-history-empty"
                class="hidden only:block rounded-xl border border-dashed border-base-300 bg-base-100 p-6 text-sm text-base-content/55 sm:col-span-2 lg:col-span-3"
              >
                Parties you leave or close will appear here with your results.
              </div>
              <article
                :for={{id, party} <- @streams.party_history}
                id={id}
                data-clicks={party.history_clicks}
                data-wins={party.history_wins}
                class="rounded-xl border border-base-300 bg-base-100 p-5 shadow-sm"
              >
                <div class="flex items-start justify-between gap-3">
                  <div class="min-w-0">
                    <h3 class="truncate font-bold">{party.name}</h3>
                    <p class="mt-1 text-xs text-base-content/45">
                      {history_date(party.history_ended_at)}
                    </p>
                  </div>
                  <span class="badge badge-ghost shrink-0">
                    {history_role_label(party.history_role)}
                  </span>
                </div>

                <div :if={party.history_role == "player"} class="mt-5 grid grid-cols-2 gap-3">
                  <div class="rounded-lg bg-base-200/60 p-3">
                    <p class="font-mono text-2xl font-black text-primary">{party.history_clicks}</p>
                    <p class="text-xs font-bold uppercase tracking-wider text-base-content/45">
                      Clicks
                    </p>
                  </div>
                  <div class="rounded-lg bg-base-200/60 p-3">
                    <p class="font-mono text-2xl font-black text-warning">{party.history_wins}</p>
                    <p class="text-xs font-bold uppercase tracking-wider text-base-content/45">
                      Wins
                    </p>
                  </div>
                </div>
                <p :if={party.history_role == "host"} class="mt-5 text-sm text-base-content/55">
                  Results and round history remain preserved for everyone who played.
                </p>

                <button
                  :if={party.history_role == "host" || is_nil(party.closed_at)}
                  id={"rejoin-party-#{party.id}"}
                  type="button"
                  phx-click="rejoin_party"
                  phx-value-code={party.code}
                  class="btn btn-outline btn-sm mt-5 w-full"
                >
                  {history_action_label(party.history_role)}
                </button>
                <p
                  :if={party.history_role == "player" && not is_nil(party.closed_at)}
                  class="mt-5 text-xs font-semibold text-base-content/45"
                >
                  Closed by host · Results remain available
                </p>
              </article>
            </div>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    username = Parties.last_used_player_name(user.id) || user.username

    {:ok,
     socket
     |> assign(:create_form, to_form(%{"name" => "", "username" => ""}, as: :party))
     |> assign(:join_form, to_form(%{"code" => "", "username" => username}, as: :join))
     |> refresh_parties()}
  end

  @impl true
  def handle_event("create_party", %{"party" => attrs}, socket) do
    case Parties.create_party(socket.assigns.current_scope, attrs) do
      {:ok, party} ->
        {:noreply, push_navigate(socket, to: ~p"/party/#{party.code}")}

      {:error, :already_in_party} ->
        {:noreply, put_flash(socket, :error, "You already have an active party.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :create_form, to_form(changeset, as: :party))}
    end
  end

  def handle_event("join_party", %{"join" => %{"code" => code, "username" => username}}, socket) do
    case Parties.join_party(socket.assigns.current_scope, code, username) do
      {:ok, _member} ->
        party = Parties.get_party_by_code(code)
        {:noreply, push_navigate(socket, to: ~p"/party/#{party.code}")}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "That party code does not exist.")}

      {:error, :host_cannot_join} ->
        {:noreply, put_flash(socket, :error, "Hosts manage the room and cannot join as players.")}

      {:error, {:already_in_party, party}} ->
        {:noreply,
         put_flash(socket, :error, "You are already in an active party: #{party.name}.")}

      {:error, :banned} ->
        {:noreply,
         put_flash(socket, :error, "You are banned from that party. The host must unban you.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :join_form, to_form(changeset, as: :join))}
    end
  end

  def handle_event("leave_party", _params, socket) do
    case Parties.leave_party(socket.assigns.active_party, socket.assigns.current_scope.user.id) do
      {:ok, :closed} ->
        {:noreply,
         socket
         |> put_flash(:info, "Party closed.")
         |> refresh_parties()}

      {:ok, :left} ->
        {:noreply,
         socket
         |> put_flash(:info, "You left the party.")
         |> refresh_parties()}

      _ ->
        {:noreply, put_flash(socket, :error, "The party could not be left.")}
    end
  end

  def handle_event("rejoin_party", %{"code" => code}, socket) do
    party = Parties.get_party_by_code_including_history(code)

    case party && Parties.rejoin_party(party, socket.assigns.current_scope) do
      {:ok, %Jeoparty.Parties.Party{} = party} ->
        {:noreply, push_navigate(socket, to: ~p"/party/#{party.code}")}

      {:ok, party, _member} ->
        {:noreply, push_navigate(socket, to: ~p"/party/#{party.code}/game")}

      {:error, :party_closed} ->
        {:noreply, put_flash(socket, :error, "The host must reopen this party first.")}

      {:error, :banned} ->
        {:noreply,
         put_flash(socket, :error, "You are banned from that party. The host must unban you.")}

      _ ->
        {:noreply, put_flash(socket, :error, "The party could not be rejoined.")}
    end
  end

  defp refresh_parties(socket) do
    user_id = socket.assigns.current_scope.user.id
    my_parties = Parties.list_parties_for_user(user_id)

    socket
    |> assign(:active_party, List.first(my_parties))
    |> assign(:my_parties, my_parties)
    |> assign(:party_count, length(my_parties))
    |> stream(:party_history, Parties.list_party_history_for_user(user_id), reset: true)
  end

  defp leave_label(party, user_id) do
    if party.host_id == user_id, do: "Close party", else: "Leave party"
  end

  defp active_party_path(%{host_id: user_id, code: code}, user_id), do: ~p"/party/#{code}"
  defp active_party_path(%{code: code}, _user_id), do: ~p"/party/#{code}/game"

  defp party_role_label(%{host_id: user_id}, user_id), do: "Host room"
  defp party_role_label(_party, _user_id), do: "Joined room"

  defp history_role_label("host"), do: "Host"
  defp history_role_label(_role), do: "Player"

  defp history_action_label("host"), do: "Reopen party"
  defp history_action_label(_role), do: "Rejoin party"

  defp leave_confirmation(party, user_id) do
    if party.host_id == user_id do
      "Close this party for everyone? You can reopen it from your history."
    else
      "Leave this party?"
    end
  end

  defp history_date(nil), do: "Past party"
  defp history_date(datetime), do: Calendar.strftime(datetime, "%b %-d, %Y · %-I:%M %p UTC")
end
