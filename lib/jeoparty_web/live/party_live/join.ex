defmodule JeopartyWeb.PartyLive.Join do
  use JeopartyWeb, :live_view

  alias Jeoparty.Parties
  alias Jeoparty.Parties.Member

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="min-h-[calc(100vh-5rem)] bg-base-200/40 px-3 py-6 sm:px-6 sm:py-16">
        <div class="mx-auto max-w-lg">
          <.link navigate={~p"/party"} class="text-sm font-semibold text-primary hover:underline">
            ← Back to your parties
          </.link>

          <div class="card mt-8 border border-base-300 bg-base-100 shadow-xl shadow-primary/5">
            <div class="card-body gap-6 p-5 sm:gap-7 sm:p-10">
              <div>
                <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">
                  You’re invited
                </p>
                <h1 class="mt-2 break-words text-3xl font-black tracking-tight sm:text-4xl">
                  Join {@party.name}
                </h1>
                <p class="mt-3 leading-7 text-base-content/60">
                  Choose the name your friends will see in the room. You can change it later in settings.
                </p>
              </div>

              <div class="rounded-2xl border border-primary/15 bg-primary/5 p-4">
                <p class="text-xs font-bold uppercase tracking-[0.16em] text-primary">Room code</p>
                <p class="mt-1 font-mono text-xl font-bold tracking-[0.2em] text-base-content sm:text-2xl sm:tracking-[0.25em]">
                  {@party.code}
                </p>
              </div>

              <.form
                for={@form}
                id="party-join-form"
                phx-submit="join"
                phx-change="validate"
                class="space-y-5"
              >
                <.input
                  field={@form[:username]}
                  type="text"
                  label="Your player name"
                  placeholder="e.g. Alex"
                  autocomplete="nickname"
                  required
                  phx-mounted={JS.focus()}
                />
                <.button
                  id="party-join-button"
                  class="btn btn-primary btn-lg w-full"
                  phx-disable-with="Joining room..."
                >
                  Enter the room <.icon name="hero-arrow-right" class="size-5" />
                </.button>
              </.form>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"code" => code} = params, _session, socket) do
    case Parties.get_party_by_code(code) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That party no longer exists.")
         |> push_navigate(to: ~p"/party")}

      party ->
        user_id = socket.assigns.current_scope.user.id

        cond do
          Parties.host?(party, user_id) or Parties.member_for_user(party, user_id) ->
            {:ok, push_navigate(socket, to: ~p"/party/#{party.code}/game")}

          Parties.banned?(party, user_id) ->
            {:ok,
             socket
             |> put_flash(:error, "You are banned from that party. The host must unban you.")
             |> push_navigate(to: ~p"/party")}

          true ->
            username =
              Parties.last_used_player_name(user_id) || socket.assigns.current_scope.user.username

            changeset =
              %Member{party_id: party.id, user_id: user_id}
              |> Ecto.Changeset.change(%{username: username})

            {:ok,
             socket
             |> assign(:party, party)
             |> assign(:form, to_form(changeset, as: :join))
             |> maybe_auto_join(params)}
        end
    end
  end

  defp maybe_auto_join(socket, params) do
    if connected?(socket) && params["party_code"] == socket.assigns.party.code do
      send(self(), :auto_join)
    end

    socket
  end

  @impl true
  def handle_info(:auto_join, socket) do
    join(socket, socket.assigns.current_scope.user.username)
  end

  @impl true
  def handle_event("validate", %{"join" => params}, socket) do
    changeset = join_changeset(socket, params) |> Map.put(:action, :validate)
    {:noreply, assign(socket, :form, to_form(changeset, as: :join))}
  end

  def handle_event("join", %{"join" => %{"username" => username}}, socket) do
    join(socket, username)
  end

  defp join(socket, username) do
    case Parties.join_party(socket.assigns.current_scope, socket.assigns.party.code, username) do
      {:ok, _member} ->
        {:noreply, push_navigate(socket, to: ~p"/party/#{socket.assigns.party.code}/game")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, as: :join))}

      {:error, :banned} ->
        {:noreply,
         put_flash(socket, :error, "You are banned from that party. The host must unban you.")}

      {:error, {:already_in_party, party}} ->
        {:noreply,
         put_flash(socket, :error, "You are already in an active party: #{party.name}.")}

      _ ->
        {:noreply, put_flash(socket, :error, "We could not join that party.")}
    end
  end

  defp join_changeset(socket, params) do
    %Member{
      party_id: socket.assigns.party.id,
      user_id: socket.assigns.current_scope.user.id
    }
    |> Member.changeset(params)
  end
end
