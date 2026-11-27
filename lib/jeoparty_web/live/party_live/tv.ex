defmodule JeopartyWeb.PartyLive.TV do
  use JeopartyWeb, :live_view

  alias Jeoparty.{Games, Parties}
  alias JeopartyWeb.PartyLive.{GameResults, Invitation, Jeopardy, TVComponents}

  @session_retry_ms 500

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    user_id = socket.assigns.current_scope.user.id

    case Parties.get_party_by_code(code) do
      %{host_id: ^user_id} = party ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))
          Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party) <> ":tv")
        end

        {:ok,
         socket
         |> assign(party: party, qr_svg: Invitation.qr_svg(Invitation.join_url(party)))
         |> assign(jeopardy_session: nil, jeopardy_active_attempt: nil, session_retry: false)
         |> stream(:gamepad_inputs, [])
         |> refresh(party)}

      _ ->
        {:ok, unavailable(socket)}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} hide_navbar={true}>
      <div id="tv-display" class="min-h-dvh bg-base-200">
        <div id="race-start-sound" phx-hook="RaceStartSound" phx-update="ignore" class="hidden"></div>
        <div id="daily-double-sound" phx-hook="DailyDoubleSound" phx-update="ignore" class="hidden">
        </div>
        <div id="jeopardy-buzz-sound" phx-hook="JeopardyBuzzSound" phx-update="ignore" class="hidden">
        </div>
        <div
          id="jeopardy-result-sound"
          phx-hook="JeopardyResultSound"
          phx-update="ignore"
          class="hidden"
        >
        </div>
        <TVComponents.lobby
          :if={not @game_visible}
          party={@party}
          qr_svg={@qr_svg}
          streams={@streams}
          member_count={@member_count}
        />
        <TVComponents.game :if={@game_visible} context={assigns} />
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def handle_info({:changed, _party_id}, socket), do: {:noreply, reload(socket)}

  def handle_info({:test_tv_sound, party_id}, %{assigns: %{party: %{id: party_id}}} = socket),
    do: {:noreply, push_event(socket, "test-tv-sound", %{})}

  def handle_info(
        {:jeopardy_result, party_id, result},
        %{assigns: %{party: %{id: party_id, game_mode: "jeopardy"}, game_visible: true}} = socket
      )
      when result in ["correct", "incorrect"] do
    {:noreply, push_event(socket, "jeopardy-result", %{result: result})}
  end

  def handle_info(:retry_session, socket),
    do: {:noreply, socket |> assign(:session_retry, false) |> reload()}

  def handle_info({:knight_changed, %{id: id} = party}, %{assigns: %{party: %{id: id}}} = socket) do
    if socket.assigns.game_visible and party.game_mode == "recently_knighted" do
      {:noreply,
       socket |> assign(:party, party) |> push_event("knight-state", party.battle_state)}
    else
      {:noreply, reload(socket)}
    end
  end

  def handle_info(
        {:gamepad_input, id, input},
        %{assigns: %{party: %{id: id, game_mode: "test_mode"}, game_visible: true}} = socket
      ) do
    {:noreply, stream_insert(socket, :gamepad_inputs, input, at: -1, limit: -50)}
  end

  def handle_info({:closed, _party_id}, socket) do
    {:noreply,
     socket |> put_flash(:info, "The party has closed.") |> push_navigate(to: ~p"/party")}
  end

  def handle_info(_, socket), do: {:noreply, socket}

  # The display deliberately accepts no game control commands.
  @impl true
  def handle_event(_, _, socket), do: {:noreply, socket}

  defp reload(socket) do
    user_id = socket.assigns.current_scope.user.id

    case Parties.get_party_by_code(socket.assigns.party.code) do
      %{host_id: ^user_id} = party -> refresh(socket, party)
      _ -> unavailable(socket)
    end
  end

  defp refresh(socket, party) do
    previous_party = socket.assigns.party
    game_visible = party.game_started or party.game_armed
    members = Parties.list_members(party)

    socket =
      assign(socket, party: party, game_visible: game_visible, member_count: length(members))

    if game_visible do
      socket
      |> refresh_game(party, members)
      |> maybe_play_race_sound(previous_party, party)
    else
      socket
      |> assign(jeopardy_session: nil, jeopardy_active_attempt: nil)
      |> stream(:members, GameResults.lobby_leaderboard(members), reset: true)
      |> stream(:gamepad_inputs, [], reset: true)
    end
  end

  defp refresh_game(socket, party, members) do
    socket
    |> assign(
      first_click: Parties.first_click(party),
      latest_round: List.first(Parties.list_round_history(party))
    )
    |> stream(:fastest_finger_results, GameResults.fastest_finger_results(party), reset: true)
    |> stream(:click_race_results, GameResults.click_race_results(party, members), reset: true)
    |> refresh_jeopardy(party, members)
    |> maybe_push_knight_state(party)
  end

  defp refresh_jeopardy(
         socket,
         %{game_mode: "jeopardy", game_started: true, game_deck_id: deck_id} = party,
         members
       )
       when not is_nil(deck_id) do
    case Games.current_session(party) do
      nil -> socket |> assign(:jeopardy_session, nil) |> retry_session()
      session -> load_jeopardy(socket, party, members, session)
    end
  end

  defp refresh_jeopardy(socket, _party, _members),
    do: assign(socket, jeopardy_session: nil, jeopardy_active_attempt: nil)

  defp load_jeopardy(socket, party, members, session) do
    attempts = Jeopardy.attempts(party, session)
    active = Enum.find(attempts, &(&1.result == "pending"))

    daily_double_started =
      not is_nil(socket.assigns.jeopardy_session) and
        Jeopardy.daily_double_started?(socket, session)

    buzzed = is_nil(socket.assigns.jeopardy_active_attempt) and not is_nil(active)
    daily_double_member = Enum.find(members, &(&1.id == session.daily_double_member_id))
    scores = Jeopardy.scores(party, session)

    socket
    |> assign(
      jeopardy_session: session,
      final_winners: Jeopardy.winners(scores),
      jeopardy_active_attempt: active,
      jeopardy_daily_double: Jeopardy.daily_double?(session),
      jeopardy_daily_double_member: daily_double_member,
      jeopardy_daily_double_max_wager: Jeopardy.max_wager(session, daily_double_member),
      jeopardy_clue_picker: Enum.find(members, &(&1.id == session.clue_picker_member_id)),
      jeopardy_completed_question_ids: Games.completed_question_ids(session)
    )
    |> stream(:jeopardy_late_attempts, Jeopardy.late_attempts(attempts, active), reset: true)
    |> stream(:jeopardy_scores, scores, reset: true)
    |> stream(:final_standings, scores, reset: true)
    |> stream(
      :final_responses,
      if(session.phase == "final_results", do: Games.final_responses(session), else: []),
      reset: true
    )
    |> maybe_sound(daily_double_started, "daily-double-revealed", %{
      question_id: session.current_question_id
    })
    |> maybe_sound(buzzed, "jeopardy-buzzed", %{})
  end

  defp retry_session(socket) do
    if connected?(socket) and not socket.assigns.session_retry do
      Process.send_after(self(), :retry_session, @session_retry_ms)
      assign(socket, :session_retry, true)
    else
      socket
    end
  end

  defp maybe_push_knight_state(socket, %{game_mode: "recently_knighted"} = party),
    do: push_event(socket, "knight-state", party.battle_state)

  defp maybe_push_knight_state(socket, _party), do: socket

  defp maybe_play_race_sound(socket, previous, party) do
    started =
      not previous.game_started and party.game_started and
        party.game_mode in ~w(click_race fastest_finger)

    maybe_sound(socket, started, "race-started", %{game_mode: party.game_mode})
  end

  defp maybe_sound(socket, true, event, payload), do: push_event(socket, event, payload)
  defp maybe_sound(socket, false, _event, _payload), do: socket

  defp unavailable(socket) do
    socket
    |> put_flash(:error, "Only the party host can open its TV display.")
    |> push_navigate(to: ~p"/party")
  end
end
