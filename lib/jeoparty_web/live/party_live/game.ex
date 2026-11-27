defmodule JeopartyWeb.PartyLive.Game do
  use JeopartyWeb, :live_view

  alias Jeoparty.{Accounts, Parties}
  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games
  alias JeopartyWeb.Avatar

  alias JeopartyWeb.PartyLive.{
    GameResults,
    GameScreenComponents,
    Jeopardy,
    Knight
  }

  @max_visible_gamepad_inputs 50
  @jeopardy_sync_interval_ms 1_000
  @answer_reveal_duration_ms 5_000

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    case Parties.get_party_by_code(code) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That party no longer exists.")
         |> push_navigate(to: ~p"/party")}

      party ->
        socket =
          socket
          |> assign(:party, party)
          |> stream(:gamepad_inputs, [])

        if Parties.host?(party, socket.assigns.current_scope.user.id) or
             Parties.member_for_user(party, socket.assigns.current_scope.user.id) do
          {:ok, refresh_game(subscribe_to_party(socket, party))}
        else
          {:ok, push_navigate(socket, to: ~p"/party/#{party.code}/join")}
        end
    end
  end

  @impl true
  def handle_params(_params, _uri, %{assigns: %{live_action: :remote, host?: true}} = socket) do
    {:noreply, assign(socket, :host_mobile_mode, true)}
  end

  def handle_params(_params, _uri, %{assigns: %{live_action: :remote}} = socket) do
    {:noreply, push_patch(socket, to: ~p"/party/#{socket.assigns.party.code}/game")}
  end

  def handle_params(_params, _uri, socket) do
    {:noreply, assign(socket, :host_mobile_mode, false)}
  end

  @impl true
  def handle_info(:delayed_go, socket) do
    socket = assign(socket, go_timer: nil, go_deadline_at_ms: nil)

    if socket.assigns.host? && socket.assigns.party.game_armed &&
         delayed_start?(socket.assigns.party) do
      case Parties.go_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
        {:ok, _party} -> {:noreply, refresh_game(socket)}
        _ -> {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_info(message, socket) when message in [:dragon_telegraph, :dragon_strike] do
    socket = assign(socket, :dragon_timer_scheduled, false)

    if socket.assigns.host? do
      case Knight.advance_dragon(socket.assigns.party, message) do
        {:ok, _party} ->
          {:noreply, refresh_game(socket)}

        _ ->
          {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_info(:finalize_knight_round, socket) do
    socket = assign(socket, :knight_finalize_timer, nil)

    if socket.assigns.host? do
      case Knight.finalize_round(socket.assigns.party) do
        {:ok, _party} -> {:noreply, socket}
        _ -> {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_info(:sync_jeopardy_player, socket) do
    socket = assign(socket, :jeopardy_sync_timer, nil)
    {:noreply, refresh_game(socket)}
  end

  def handle_info({:return_to_jeopardy_board, question_id}, socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code)

    with {:ok, session} <- Games.ensure_session(party),
         true <- session.phase == "answer_revealed",
         true <- session.current_question_id == question_id,
         {:ok, _session} <-
           Games.skip_question(party, socket.assigns.current_scope.user.id) do
      {:noreply, refresh_game(socket)}
    else
      _ -> {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:changed, _party_id}, socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code)
    user_id = socket.assigns.current_scope.user.id

    if Parties.banned?(party, user_id) do
      {:noreply,
       socket
       |> put_flash(:error, "You were kicked and banned from that party.")
       |> push_navigate(to: ~p"/party")}
    else
      {:noreply, refresh_game(socket)}
    end
  end

  def handle_info({:knight_changed, party}, socket) do
    socket = schedule_knight_finalization(socket, party)

    if socket.assigns.host? && not socket.assigns.host_mobile_mode do
      {:noreply,
       socket
       |> assign(:party, party)
       |> push_knight_state(Knight.state_payload(party, socket.assigns.current_scope.user.id))}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:closed, _party_id}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "The host closed the party.")
     |> push_navigate(to: ~p"/")}
  end

  @impl true
  def handle_info({:gamepad_input, party_id, input}, socket)
      when socket.assigns.party.id == party_id do
    if socket.assigns.host? do
      {:noreply,
       stream_insert(socket, :gamepad_inputs, input,
         at: -1,
         limit: -@max_visible_gamepad_inputs
       )}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("click", _params, socket) do
    if socket.assigns.party.game_mode == "jeopardy" do
      case Jeopardy.buzz(socket.assigns.party, socket.assigns.current_scope.user.id) do
        {:ok, _attempt} -> {:noreply, refresh_game(socket)}
        _ -> {:noreply, socket}
      end
    else
      handle_standard_click(socket)
    end
  end

  def handle_event("lobby_click", _params, socket) do
    if socket.assigns.current_member && not socket.assigns.party.game_started &&
         not socket.assigns.party.game_armed do
      _ =
        Parties.increment_lobby_click(socket.assigns.party, socket.assigns.current_scope.user.id)
    end

    {:noreply, socket}
  end

  def handle_event("resolve_attempt", %{"attempt-id" => attempt_id, "result" => result}, socket) do
    case Jeopardy.resolve_attempt(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           attempt_id,
           result
         ) do
      {:ok, session} ->
        broadcast_jeopardy_result(socket.assigns.party, result)
        {:noreply, schedule_answer_return(socket, session)}

      _ ->
        {:noreply, put_flash(socket, :error, "That attempt is no longer pending.")}
    end
  end

  def handle_event("gamepad_input", params, socket) do
    case gamepad_input(params, socket.assigns.gamepad_type) do
      {:ok, kind, value} -> broadcast_gamepad_input(socket, kind, value)
      :ignore -> {:noreply, socket}
    end
  end

  def handle_event(
        "knight_input",
        %{"input" => "joystick", "x" => x, "y" => y, "phase" => phase},
        socket
      )
      when is_number(x) and is_number(y) do
    if phase == "move" do
      case Knight.joystick(
             socket.assigns.party,
             socket.assigns.current_scope.user.id,
             x,
             y
           ) do
        {:ok, _party} -> {:noreply, socket}
        _ -> {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("knight_input", %{"input" => input} = params, socket)
      when input in ~w(up down left right a b x y) do
    case {input, Map.get(params, "phase", "press")} do
      {"b", phase} when phase in ~w(up cancel) -> apply_knight_input(socket, "b_release")
      {"a", "up"} -> apply_knight_input(socket, "a_release")
      {"a", "cancel"} -> apply_knight_input(socket, "a_cancel")
      {_input, phase} when phase in ~w(down press) -> apply_knight_input(socket, input)
      _ -> {:noreply, socket}
    end
  end

  def handle_event("knight_input", _params, socket), do: {:noreply, socket}

  def handle_event("summon_dragon", _params, socket) do
    case Knight.summon_dragon(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} ->
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("restart_match", _params, socket) do
    case Parties.restart_match(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "Only the host can restart this match.")}
    end
  end

  def handle_event("play_knight_again", _params, socket) do
    socket = cancel_knight_finalization(socket)

    case Knight.play_again(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "The next knight round could not be started.")}
    end
  end

  def handle_event("go_game", _params, socket) do
    if socket.assigns.party.game_armed && delayed_start?(socket.assigns.party) do
      schedule_delayed_go(socket)
    else
      start_prepared_game(socket)
    end
  end

  def handle_event("test_tv_sound", _params, %{assigns: %{host?: true}} = socket) do
    party = socket.assigns.party

    Phoenix.PubSub.broadcast(
      Jeoparty.PubSub,
      Parties.topic(party) <> ":tv",
      {:test_tv_sound, party.id}
    )

    {:noreply, socket}
  end

  def handle_event("test_tv_sound", _params, socket), do: {:noreply, socket}

  def handle_event("return_to_lobby", _params, socket) do
    case Parties.cancel_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} ->
        {:noreply, reset_go_timer(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "The game could not be returned to the lobby.")}
    end
  end

  def handle_event("prepare_remote_game", _params, socket) do
    party = socket.assigns.party
    user_id = socket.assigns.current_scope.user.id

    result =
      cond do
        party.game_queue != [] -> Parties.prepare_next_game(party, user_id)
        party.game_mode == "jeopardy" and is_nil(party.game_deck_id) -> {:error, :deck_required}
        true -> Parties.start_game(party, user_id)
      end

    case result do
      {:ok, _party} ->
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply,
         put_flash(socket, :error, "The game could not be prepared. Check the party settings.")}
    end
  end

  def handle_event("select_question", %{"question-id" => question_id}, socket) do
    case Jeopardy.select_question(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           question_id
         ) do
      {:ok, _session} ->
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "That clue is not available.")}
    end
  end

  def handle_event("assign_daily_double", %{"member-id" => member_id}, socket) do
    case Jeopardy.assign_daily_double(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           member_id
         ) do
      {:ok, _session} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "That player cannot receive this Daily Double.")}
    end
  end

  def handle_event("max_daily_double_wager", _params, socket) do
    form =
      to_form(
        %{"wager" => socket.assigns.jeopardy_daily_double_max_wager},
        as: :daily_double
      )

    {:noreply, assign(socket, :daily_double_wager_form, form)}
  end

  def handle_event(
        "submit_daily_double_wager",
        %{"daily_double" => %{"wager" => wager}},
        socket
      ) do
    case Jeopardy.submit_wager(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           wager
         ) do
      {:ok, _session} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "Enter a wager within the allowed amount.")}
    end
  end

  def handle_event("reveal_jeopardy_answer", _params, socket) do
    case Jeopardy.reveal_answer(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, session} ->
        {:noreply, socket |> schedule_answer_return(session) |> refresh_game()}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("skip_jeopardy_question", _params, socket) do
    case Jeopardy.skip_question(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _session} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "Only the host can skip the active clue.")}
    end
  end

  def handle_event("toggle_identity", _params, socket) do
    {:noreply, update(socket, :editing_identity, &(!&1))}
  end

  def handle_event("toggle_host_mobile_mode", _params, socket) do
    if socket.assigns.host? do
      path =
        if socket.assigns.host_mobile_mode,
          do: ~p"/party/#{socket.assigns.party.code}/game",
          else: ~p"/party/#{socket.assigns.party.code}/game/remote"

      {:noreply, push_patch(socket, to: path)}
    else
      {:noreply, socket}
    end
  end

  def handle_event(
        "select_avatar_collection",
        %{"avatar_collection" => %{"collection" => collection}},
        socket
      ) do
    collection =
      if collection in Enum.map(Avatar.collection_options(), &elem(&1, 1)),
        do: collection,
        else: socket.assigns.avatar_collection

    {:noreply,
     assign(socket,
       avatar_collection: collection,
       avatar_collection_form: avatar_collection_form(collection)
     )}
  end

  def handle_event("save_identity", %{"user" => attrs}, socket) do
    if identity_editable?(socket.assigns.party) do
      case Accounts.update_user_profile(socket.assigns.current_scope.user, attrs) do
        {:ok, user} ->
          Parties.broadcast(socket.assigns.party, :changed)

          {:noreply,
           socket
           |> assign(:current_scope, Scope.for_user(user))
           |> assign(:editing_identity, false)
           |> refresh_game()}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, assign(socket, :profile_form, to_form(changeset, action: :insert))}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("begin_final_jeopardy", _params, socket) do
    case Jeopardy.begin_final(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _session} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "Final Jeopardy is not available yet.")}
    end
  end

  def handle_event("reveal_final_results", _params, socket) do
    case Games.reveal_final_results(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _} ->
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply,
         put_flash(socket, :error, "All players must submit and have their answers judged first.")}
    end
  end

  def handle_event("reveal_final_winner", _params, socket) do
    case Games.reveal_final_winner(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _} -> {:noreply, refresh_game(socket)}
      _ -> {:noreply, put_flash(socket, :error, "The final winner is not available yet.")}
    end
  end

  def handle_event("change_final_response", %{"final_response" => params}, socket) do
    attrs =
      Map.merge(socket.assigns.final_response_form.params, Map.take(params, ["wager", "answer"]))

    {:noreply,
     assign(socket,
       final_response_form: to_form(attrs, as: :final_response),
       final_response_error: nil
     )}
  end

  def handle_event("submit_final_response", %{"final_response" => params}, socket) do
    case Games.submit_final_response(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           params
         ) do
      {:ok, _response} ->
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply,
         socket
         |> assign(:final_response_form, to_form(params, as: :final_response))
         |> assign(
           :final_response_error,
           "Enter an answer and a wager between zero and your available score."
         )}
    end
  end

  def handle_event(
        "resolve_final_response",
        %{"response-id" => response_id, "result" => result},
        socket
      ) do
    case Jeopardy.resolve_final_response(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           response_id,
           result
         ) do
      {:ok, _response} ->
        broadcast_jeopardy_result(socket.assigns.party, result)
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "That final response is no longer pending.")}
    end
  end

  def handle_event("end_round", _params, socket) do
    case Parties.end_round(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, %{game_mode: "click_race"} = party} when not socket.assigns.host_mobile_mode ->
        if socket.assigns.host_mobile_mode do
          {:noreply, refresh_game(socket)}
        else
          {:noreply, push_navigate(socket, to: ~p"/party/#{party.code}")}
        end

      {:ok, _party} ->
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "Only the host can end the round.")}
    end
  end

  def handle_event("skip_to_next_game", _params, socket) do
    case Parties.skip_to_next_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, _party} ->
        {:noreply, reset_go_timer(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "The next queued game is not available.")}
    end
  end

  defp reset_go_timer(socket) do
    if socket.assigns.go_timer,
      do: Process.cancel_timer(socket.assigns.go_timer, async: false, info: false)

    socket |> assign(go_timer: nil, go_deadline_at_ms: nil) |> refresh_game()
  end

  defp handle_standard_click(socket) do
    if standard_click_available?(socket.assigns) do
      socket.assigns.party
      |> Parties.increment_click(socket.assigns.current_scope.user.id)
      |> standard_click_result(socket)
    else
      {:noreply, socket}
    end
  end

  defp apply_knight_input(socket, input) do
    case Knight.input(
           socket.assigns.party,
           socket.assigns.current_scope.user.id,
           input
         ) do
      {:ok, _party} -> {:noreply, socket}
      _ -> {:noreply, socket}
    end
  end

  defp standard_click_available?(%{current_member: nil}), do: false

  defp standard_click_available?(%{party: %{game_started: true, game_mode: "click_race"}}),
    do: true

  defp standard_click_available?(%{party: %{game_started: true}, current_click_at: nil}),
    do: true

  defp standard_click_available?(%{
         party: %{game_armed: true, started_at: started_at, game_mode: game_mode}
       })
       when not is_nil(started_at),
       do: game_mode in ["fastest_finger", "click_race"]

  defp standard_click_available?(_assigns), do: false

  defp standard_click_result(
         {:ok, member},
         %{assigns: %{party: %{game_mode: "click_race"}}} = socket
       ),
       do: {:reply, %{round_clicks: member.round_clicks}, socket}

  defp standard_click_result({:ok, _member}, socket), do: {:noreply, refresh_game(socket)}
  defp standard_click_result({:error, _reason}, socket), do: {:noreply, socket}

  defp schedule_delayed_go(socket) do
    if socket.assigns[:go_timer] do
      {:noreply, socket}
    else
      case Parties.begin_delayed_start(
             socket.assigns.party,
             socket.assigns.current_scope.user.id
           ) do
        {:ok, party} ->
          delay_ms = delayed_go_ms(party)
          timer = Process.send_after(self(), :delayed_go, delay_ms)
          deadline_at_ms = System.system_time(:millisecond) + delay_ms

          {:noreply,
           socket
           |> assign(:party, party)
           |> assign(:go_timer, timer)
           |> assign(:go_deadline_at_ms, deadline_at_ms)
           |> put_flash(:info, "GO! queued. The round will start after a random delay.")}

        _ ->
          {:noreply, socket}
      end
    end
  end

  defp delayed_go_ms(%{game_mode: "click_race"}), do: :rand.uniform(8_001) + 1_999
  defp delayed_go_ms(_party), do: :rand.uniform(10_001) + 4_999

  defp start_prepared_game(socket) do
    case Parties.go_game(socket.assigns.party, socket.assigns.current_scope.user.id) do
      {:ok, party} ->
        if party.game_mode == "jeopardy", do: Games.ensure_session(party)
        {:noreply, refresh_game(socket)}

      _ ->
        {:noreply, put_flash(socket, :error, "Only the host can start a prepared game.")}
    end
  end

  defp gamepad_input(%{"input" => "button"}, :button), do: {:ok, "button", "button"}

  defp gamepad_input(_params, _gamepad_type), do: :ignore

  defp broadcast_jeopardy_result(party, result) do
    Phoenix.PubSub.broadcast(
      Jeoparty.PubSub,
      Parties.topic(party) <> ":tv",
      {:jeopardy_result, party.id, result}
    )
  end

  defp refresh_game(socket) do
    party = Parties.get_party_by_code(socket.assigns.party.code)
    race_started? = race_started?(socket.assigns.party, party)
    user_id = socket.assigns.current_scope.user.id
    members = Parties.list_members(party)
    current_member = Enum.find(members, &(&1.user_id == user_id))
    click_race_results = GameResults.click_race_results(party, members)

    current_race_result =
      Enum.find(click_race_results, &(current_member && &1.id == current_member.id))

    current_fast_result = Parties.current_fastest_finger_result(party, user_id)
    user = socket.assigns.current_scope.user
    avatar_collection = selected_avatar_collection(socket, user)

    gamepad_type = gamepad_type(party.game_mode)
    jeopardy_session = Jeopardy.session(party)
    daily_double_started? = Jeopardy.daily_double_started?(socket, jeopardy_session)
    jeopardy_attempts = Jeopardy.attempts(party, jeopardy_session)
    jeopardy_active_attempt = Enum.find(jeopardy_attempts, &(&1.result == "pending"))

    jeopardy_buzz_started? =
      Map.has_key?(socket.assigns, :jeopardy_active_attempt) and
        is_nil(socket.assigns.jeopardy_active_attempt) and not is_nil(jeopardy_active_attempt)

    jeopardy_late_attempts = Jeopardy.late_attempts(jeopardy_attempts, jeopardy_active_attempt)
    jeopardy_buzz_reset = is_nil(jeopardy_active_attempt) and jeopardy_attempts != []
    jeopardy_current_category = Jeopardy.current_category(jeopardy_session)
    jeopardy_daily_double = Jeopardy.daily_double?(jeopardy_session)
    jeopardy_scores = Jeopardy.scores(party, jeopardy_session)
    final_responses = Jeopardy.final_responses(party, jeopardy_session)
    final_ready = Games.final_responses_ready?(members, final_responses)
    jeopardy_completed_question_ids = Games.completed_question_ids(jeopardy_session)
    jeopardy_board_complete = Games.board_complete?(jeopardy_session)

    jeopardy_daily_double_member =
      Enum.find(members, &(&1.id == jeopardy_session.daily_double_member_id))

    jeopardy_clue_picker =
      Enum.find(members, &(&1.id == jeopardy_session.clue_picker_member_id))

    jeopardy_daily_double_max_wager =
      Jeopardy.max_wager(jeopardy_session, jeopardy_daily_double_member)

    socket =
      socket
      |> assign(:party, party)
      |> assign(:host?, Parties.host?(party, user_id))
      |> assign(:members, members)
      |> assign(:current_member, current_member)
      |> assign(:current_race_result, current_race_result)
      |> assign_final_player(current_member, jeopardy_scores, final_responses)
      |> assign_final_response_draft(jeopardy_session)
      |> assign_new(:editing_identity, fn -> false end)
      |> assign_new(:go_timer, fn -> nil end)
      |> assign_new(:go_deadline_at_ms, fn -> nil end)
      |> assign_new(:host_mobile_mode, fn -> false end)
      |> assign_new(:dragon_timer_scheduled, fn -> false end)
      |> assign_new(:knight_finalize_timer, fn -> nil end)
      |> assign(:current_rank, current_rank(current_member))
      |> assign(
        :current_click_at,
        current_click_at(current_fast_result, current_member, party, user_id)
      )
      |> assign(:current_fast_result, current_fast_result)
      |> assign(:first_click, Parties.first_click(party))
      |> assign(:latest_round, List.first(Parties.list_round_history(party)))
      |> assign(:gamepad_type, gamepad_type)
      |> assign(:avatar_collection, avatar_collection)
      |> assign(:avatar_collection_form, avatar_collection_form(avatar_collection))
      |> assign(:profile_form, to_form(Accounts.change_user_profile(user)))
      |> assign(:jeopardy_session, jeopardy_session)
      |> assign(:jeopardy_active_attempt, jeopardy_active_attempt)
      |> assign(:jeopardy_buzz_reset, jeopardy_buzz_reset)
      |> assign(:jeopardy_current_category, jeopardy_current_category)
      |> assign(:jeopardy_daily_double, jeopardy_daily_double)
      |> assign(:jeopardy_completed_question_ids, jeopardy_completed_question_ids)
      |> assign(:jeopardy_board_complete, jeopardy_board_complete)
      |> assign(:final_results_ready, final_ready)
      |> assign(:final_winners, Jeopardy.winners(jeopardy_scores))
      |> assign(:jeopardy_daily_double_member, jeopardy_daily_double_member)
      |> assign(:jeopardy_clue_picker, jeopardy_clue_picker)
      |> assign(:jeopardy_daily_double_max_wager, jeopardy_daily_double_max_wager)
      |> assign(
        :daily_double_wager_form,
        to_form(%{"wager" => jeopardy_daily_double_max_wager}, as: :daily_double)
      )
      |> stream(:fastest_finger_results, GameResults.fastest_finger_results(party), reset: true)
      |> stream(:click_race_results, click_race_results, reset: true)
      |> stream(:jeopardy_attempts, jeopardy_attempts, reset: true)
      |> stream(:jeopardy_late_attempts, jeopardy_late_attempts, reset: true)
      |> stream(:jeopardy_scores, jeopardy_scores, reset: true)
      |> stream(:final_standings, jeopardy_scores, reset: true)
      |> stream(:final_responses, final_responses, reset: true)
      |> schedule_jeopardy_player_sync()

    socket =
      socket
      |> schedule_dragon_timer(party)
      |> schedule_knight_finalization(party)

    socket =
      if daily_double_started? && socket.assigns.host? && not socket.assigns.host_mobile_mode do
        push_event(socket, "daily-double-revealed", %{
          question_id: jeopardy_session.current_question_id
        })
      else
        socket
      end

    socket =
      socket
      |> push_knight_state(Knight.state_payload(party, user_id))
      |> push_jeopardy_buzz_sound(jeopardy_buzz_started?)

    if race_started? do
      push_event(socket, "race-started", %{game_mode: party.game_mode})
    else
      socket
    end
  end

  defp assign_final_player(socket, nil, _scores, _responses),
    do: assign(socket, final_score: 0, final_max_wager: 0, final_response_submitted: false)

  defp assign_final_player(socket, member, scores, responses) do
    score = Enum.find(scores, &(&1.id == member.id))
    submitted = Enum.any?(responses, &(&1.member_id == member.id))

    assign(socket,
      final_score: (score && score.score) || 0,
      final_max_wager: max((score && score.score) || 0, 0),
      final_response_submitted: submitted
    )
  end

  defp assign_final_response_draft(socket, session) do
    session_id = Map.get(session, :id)

    if Map.has_key?(socket.assigns, :final_response_form) and
         socket.assigns[:final_response_session_id] == session_id do
      socket
    else
      assign(socket,
        final_response_session_id: session_id,
        final_response_form: to_form(%{"wager" => "0", "answer" => ""}, as: :final_response),
        final_response_error: nil
      )
    end
  end

  defp schedule_dragon_timer(socket, party) do
    case Knight.timer(party, socket.assigns.host?, socket.assigns[:dragon_timer_scheduled]) do
      {message, delay} ->
        Process.send_after(self(), message, delay)
        assign(socket, :dragon_timer_scheduled, true)

      nil ->
        socket
    end
  end

  defp schedule_knight_finalization(socket, party) do
    delay = Knight.finalization_delay(party)

    if socket.assigns.host? && is_integer(delay) && is_nil(socket.assigns[:knight_finalize_timer]) do
      timer = Process.send_after(self(), :finalize_knight_round, delay)
      assign(socket, :knight_finalize_timer, timer)
    else
      socket
    end
  end

  defp cancel_knight_finalization(%{assigns: %{knight_finalize_timer: nil}} = socket),
    do: socket

  defp cancel_knight_finalization(socket) do
    Process.cancel_timer(socket.assigns.knight_finalize_timer, async: false, info: false)
    assign(socket, :knight_finalize_timer, nil)
  end

  defp push_knight_state(socket, {:ok, battle_state}),
    do: push_event(socket, "knight-state", battle_state)

  defp push_knight_state(socket, :ignore), do: socket

  defp push_jeopardy_buzz_sound(
         %{assigns: %{host?: true, host_mobile_mode: false}} = socket,
         true
       ),
       do: push_event(socket, "jeopardy-buzzed", %{})

  defp push_jeopardy_buzz_sound(socket, _buzz_started?), do: socket

  defp subscribe_to_party(socket, party) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))
    socket
  end

  # ponytail: polling is a cross-node safety net; remove it when production PubSub is guaranteed.
  defp schedule_jeopardy_player_sync(socket) do
    if connected?(socket) && not socket.assigns.host? &&
         socket.assigns.party.game_mode == "jeopardy" &&
         is_nil(socket.assigns[:jeopardy_sync_timer]) do
      timer = Process.send_after(self(), :sync_jeopardy_player, @jeopardy_sync_interval_ms)
      assign(socket, :jeopardy_sync_timer, timer)
    else
      socket
    end
  end

  defp schedule_answer_return(socket, %{
         phase: "answer_revealed",
         current_question_id: question_id
       })
       when not is_nil(question_id) do
    Process.send_after(
      self(),
      {:return_to_jeopardy_board, question_id},
      @answer_reveal_duration_ms
    )

    socket
  end

  defp schedule_answer_return(socket, _session), do: socket

  defp race_started?(previous_party, party) do
    not previous_party.game_started and party.game_started and
      party.game_mode in ["click_race", "fastest_finger"]
  end

  defp selected_avatar_collection(socket, user),
    do: socket.assigns[:avatar_collection] || Avatar.collection_for(user.avatar)

  defp current_rank(nil), do: nil
  defp current_rank(member), do: member.rank

  defp current_click_at(%{clicked_at: clicked_at}, _member, _party, _user_id)
       when not is_nil(clicked_at),
       do: clicked_at

  defp current_click_at(_result, nil, _party, _user_id), do: nil

  defp current_click_at(_result, _member, party, user_id),
    do: Parties.latest_click_at(party, user_id)

  defp avatar_collection_form(collection),
    do: to_form(%{"collection" => collection}, as: :avatar_collection)

  defp delayed_start?(%{game_mode: game_mode}),
    do: game_mode in ["fastest_finger", "click_race"]

  defp identity_editable?(party), do: not party.game_started and not party.game_armed

  defp gamepad_type("recently_knighted"), do: :controller
  defp gamepad_type(_game_mode), do: :button

  defp broadcast_gamepad_input(socket, kind, value) do
    if socket.assigns.party.game_mode == "test_mode" && socket.assigns.current_member do
      input = %{
        id: "gamepad-input-#{System.unique_integer([:positive])}",
        username: socket.assigns.current_member.username,
        gamepad: "Button",
        kind: kind,
        value: value
      }

      Parties.broadcast_gamepad_input(socket.assigns.party, input)
    end

    {:noreply, socket}
  end
end
