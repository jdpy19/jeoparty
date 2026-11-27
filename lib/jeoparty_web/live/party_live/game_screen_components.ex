defmodule JeopartyWeb.PartyLive.GameScreenComponents do
  @moduledoc "Shared game-screen chrome and delegation to game-specific experiences."

  use JeopartyWeb, :html

  alias Jeoparty.Parties
  alias JeopartyWeb.Avatar

  alias JeopartyWeb.PartyLive.{
    ClickRaceComponents,
    FastestFingerComponents,
    GameComponents,
    JeopardyComponents,
    KnightComponents,
    TestModeComponents
  }

  attr :host?, :boolean, required: true
  attr :host_mobile_mode, :boolean, required: true
  attr :party, :map, required: true
  attr :first_click, :any, default: nil
  attr :latest_round, :map, required: true
  attr :current_member, :any, default: nil
  attr :current_race_result, :any, default: nil
  attr :current_rank, :any, default: nil
  attr :current_click_at, :any, default: nil
  attr :current_fast_result, :any, default: nil
  attr :editing_identity, :boolean, required: true
  attr :current_scope, :any, required: true
  attr :avatar_collection, :string, required: true
  attr :avatar_collection_form, :any, required: true
  attr :profile_form, :any, required: true
  attr :go_timer, :any, default: nil
  attr :go_deadline_at_ms, :any, default: nil
  attr :gamepad_type, :atom, required: true
  attr :streams, :any, required: true
  attr :members, :list, required: true
  attr :jeopardy_session, :map, required: true
  attr :jeopardy_active_attempt, :any, default: nil
  attr :jeopardy_daily_double, :boolean, required: true
  attr :jeopardy_daily_double_member, :any, default: nil
  attr :jeopardy_daily_double_max_wager, :integer, required: true
  attr :jeopardy_clue_picker, :any, default: nil
  attr :jeopardy_completed_question_ids, :list, required: true
  attr :jeopardy_board_complete, :boolean, required: true
  attr :daily_double_wager_form, :any, required: true
  attr :final_response_form, :any, required: true
  attr :final_response_submitted, :boolean, required: true
  attr :final_response_error, :any, default: nil
  attr :final_max_wager, :integer, required: true
  attr :final_score, :integer, required: true
  attr :final_results_ready, :boolean, required: true
  attr :final_winners, :list, required: true
  attr :rest, :global, default: %{}

  def page(assigns) do
    assigns =
      assigns
      |> assign(:screen, screen(assigns))
      |> assign(:button_class, button_color_class(assigns.current_scope.user.button_color))
      |> assign(:avatar_options, avatar_options(assigns.avatar_collection))

    ~H"""
    <div
      class={screen_classes(@host?, @host_mobile_mode, @party, @first_click, @jeopardy_session)}
      {@rest}
    >
      <.sound_hooks host?={@host?} host_mobile_mode={@host_mobile_mode} />
      <GameComponents.player_header
        :if={not @host?}
        current_member={@current_member}
        user={@current_scope.user}
        party={@party}
        current_rank={@current_rank}
        match_wins={Parties.match_wins_for(@party, @current_scope.user.id)}
        identity_editable={identity_editable?(@party)}
      />
      <.display_mode_button :if={@host? && @host_mobile_mode} />
      <.game_stage context={assigns} />
      <button
        :if={@screen == :host_remote}
        id="remote-return-to-lobby"
        type="button"
        phx-click="return_to_lobby"
        data-confirm="Return to the lobby and end the current game?"
        class="btn btn-outline mt-6 w-full"
      >
        Return to lobby
      </button>
    </div>
    """
  end

  attr :host?, :boolean, required: true
  attr :host_mobile_mode, :boolean, required: true

  defp sound_hooks(assigns) do
    ~H"""
    <div id="race-start-sound" phx-hook="RaceStartSound" phx-update="ignore" class="hidden"></div>
    <div
      :if={@host? && not @host_mobile_mode}
      id="daily-double-sound"
      phx-hook="DailyDoubleSound"
      phx-update="ignore"
      class="hidden"
    >
    </div>
    <div
      :if={@host? && not @host_mobile_mode}
      id="jeopardy-buzz-sound"
      phx-hook="JeopardyBuzzSound"
      phx-update="ignore"
      class="hidden"
    >
    </div>
    """
  end

  defp display_mode_button(assigns) do
    ~H"""
    <button
      id="exit-host-mobile-mode"
      type="button"
      phx-click="toggle_host_mobile_mode"
      class="btn btn-sm fixed right-[max(0.75rem,env(safe-area-inset-right))] top-[max(0.75rem,env(safe-area-inset-top))] z-40 inline-flex shadow-lg"
    >
      <.icon name="hero-computer-desktop" class="size-4" /> Display mode
    </button>
    """
  end

  attr :context, :map, required: true

  defp game_stage(assigns) do
    ~H"""
    <div class={stage_classes(@context.host?, @context.host_mobile_mode)}>
      <.host_overview :if={@context.host? && not @context.host_mobile_mode} context={@context} />
      <.content_frame :if={@context.screen != :host_standard} context={@context} />
    </div>
    """
  end

  attr :context, :map, required: true

  defp host_overview(assigns) do
    ~H"""
    <GameComponents.host_header party={@context.party} remote_mode_available={true} />
    <GameComponents.round_status
      party={@context.party}
      first_click={@context.first_click}
      latest_round={@context.latest_round}
      go_timer={@context.go_timer}
    />
    <.host_results context={@context} />
    """
  end

  attr :context, :map, required: true

  defp host_results(%{context: %{party: %{game_mode: "fastest_finger"}}} = assigns) do
    ~H"""
    <FastestFingerComponents.host_results
      party={@context.party}
      first_click={@context.first_click}
      results={@context.streams.fastest_finger_results}
    />
    """
  end

  defp host_results(%{context: %{party: %{game_mode: "click_race"}}} = assigns) do
    ~H"""
    <ClickRaceComponents.host_results
      party={@context.party}
      latest_round={@context.latest_round}
      results={@context.streams.click_race_results}
    />
    """
  end

  defp host_results(assigns) do
    ~H"""
    """
  end

  attr :context, :map, required: true

  defp content_frame(assigns) do
    ~H"""
    <div
      id="game-content-frame"
      class={content_frame_classes(@context.host?, @context.host_mobile_mode, @context.party)}
    >
      <div class={content_body_classes(@context.host?, @context.host_mobile_mode, @context.party)}>
        <GameComponents.identity_editor
          :if={
            @context.current_member && @context.editing_identity &&
              identity_editable?(@context.party)
          }
          avatar_collection_form={@context.avatar_collection_form}
          profile_form={@context.profile_form}
          avatar_options={@context.avatar_options}
        />
        <.screen_content context={@context} />
      </div>
    </div>
    """
  end

  attr :context, :map, required: true

  defp screen_content(
         %{
           context: %{
             current_member: %{},
             editing_identity: true,
             party: %{game_started: false, game_armed: false}
           }
         } = assigns
       ) do
    ~H"""
    """
  end

  defp screen_content(%{context: %{host?: true, host_mobile_mode: false}} = assigns) do
    ~H"""
    <.host_display context={@context} />
    """
  end

  defp screen_content(assigns) do
    ~H"""
    <.experience context={@context} />
    """
  end

  attr :context, :map, required: true

  defp host_display(%{context: %{screen: :host_lobby}} = assigns) do
    ~H"""
    <GameComponents.host_lobby party={@context.party} />
    """
  end

  defp host_display(%{context: %{screen: :host_jeopardy}} = assigns) do
    ~H"""
    <JeopardyComponents.host_display
      party={@context.party}
      session={@context.jeopardy_session}
      active_attempt={@context.jeopardy_active_attempt}
      late_attempts={@context.streams.jeopardy_late_attempts}
      daily_double={@context.jeopardy_daily_double}
      daily_double_member={@context.jeopardy_daily_double_member}
      daily_double_max_wager={@context.jeopardy_daily_double_max_wager}
      clue_picker={@context.jeopardy_clue_picker}
      completed_question_ids={@context.jeopardy_completed_question_ids}
      scores={@context.streams.jeopardy_scores}
      final_responses={@context.streams.final_responses}
      final_winners={@context.final_winners}
      final_standings={@context.streams.final_standings}
    />
    """
  end

  defp host_display(%{context: %{screen: :host_knight}} = assigns) do
    ~H"""
    <KnightComponents.arena party={@context.party} battle_state={@context.party.battle_state} />
    """
  end

  defp host_display(assigns) do
    ~H"""
    """
  end

  attr :context, :map, required: true

  defp experience(%{context: %{screen: :player_lobby}} = assigns) do
    ~H"""
    <div
      id="player-lobby"
      class="flex h-full min-h-0 flex-col px-4 pb-[max(1rem,env(safe-area-inset-bottom))]"
    >
      <GameComponents.lobby_clicker
        member={@context.current_member}
        button_class={@context.button_class}
      />
      <.link
        id="propose-category-link"
        navigate={~p"/party/#{@context.party.code}/categories/new"}
        class="btn btn-outline w-full shrink-0 touch-manipulation"
      >
        <.icon name="hero-light-bulb" class="size-5" /> Propose a category
      </.link>
    </div>
    """
  end

  defp experience(
         %{context: %{screen: :player_jeopardy, jeopardy_session: %{phase: phase}}} =
           assigns
       )
       when phase in ["final_results", "final_winner"] do
    ~H"""
    <div id="final-results-player" class="grid h-full place-items-center text-center">
      <p class="text-2xl font-black">See the results on the TV</p>
    </div>
    """
  end

  defp experience(
         %{
           context: %{screen: :host_remote, party: %{game_mode: "click_race", game_started: true}}
         } = assigns
       ) do
    ~H"""
    <button
      id="host-end-round-button"
      type="button"
      phx-click="end_round"
      class="btn btn-primary w-full"
    >
      End round
    </button>
    """
  end

  defp experience(%{context: %{screen: :host_remote}} = assigns) do
    ~H"""
    <JeopardyComponents.remote_controls
      party={@context.party}
      go_timer={@context.go_timer}
      go_deadline_at_ms={@context.go_deadline_at_ms}
      jeopardy_session={@context.jeopardy_session}
      jeopardy_active_attempt={@context.jeopardy_active_attempt}
      jeopardy_late_attempts={@context.streams.jeopardy_late_attempts}
      jeopardy_clue_picker={@context.jeopardy_clue_picker}
      jeopardy_completed_question_ids={@context.jeopardy_completed_question_ids}
      jeopardy_board_complete={@context.jeopardy_board_complete}
      final_responses={@context.streams.final_responses}
      final_results_ready={@context.final_results_ready}
      members={@context.members}
    />
    """
  end

  defp experience(%{context: %{screen: :host_remote_lobby}} = assigns) do
    ~H"""
    <div
      id="host-remote-lobby"
      class="space-y-5 rounded-2xl border border-base-300 bg-base-100 p-6 text-center"
    >
      <p class="text-sm font-bold uppercase tracking-widest text-primary">Host remote</p>
      <h2 class="text-3xl font-black">{@context.party.name}</h2>
      <p class="text-base-content/65">
        The TV is showing the lobby. Prepare a game when everyone is ready.
      </p>
      <button
        id="remote-prepare-game"
        type="button"
        phx-click="prepare_remote_game"
        class="btn btn-primary btn-lg w-full"
      >
        Prepare {if @context.party.game_queue == [],
          do: Parties.game_mode_label(@context.party.game_mode),
          else: "next game"}
      </button>
      <button
        id="remote-test-tv-sound"
        type="button"
        phx-click="test_tv_sound"
        class="btn btn-outline w-full"
      >
        Test TV sound
      </button>
      <.link navigate={~p"/party/#{@context.party.code}"} class="btn btn-outline w-full">Manage party</.link>
    </div>
    """
  end

  defp experience(%{context: %{screen: :player_knight}} = assigns) do
    ~H"""
    <KnightComponents.player_controller />
    """
  end

  defp experience(
         %{context: %{screen: :player_jeopardy, jeopardy_session: %{phase: "final_jeopardy"}}} =
           assigns
       ) do
    ~H"""
    <JeopardyComponents.final_player
      form={@context.final_response_form}
      submitted={@context.final_response_submitted}
      error={@context.final_response_error}
      max_wager={@context.final_max_wager}
      score={@context.final_score}
    />
    """
  end

  defp experience(%{context: %{screen: :player_jeopardy}} = assigns) do
    ~H"""
    <JeopardyComponents.player_screen
      session={@context.jeopardy_session}
      member={@context.current_member}
      daily_double={@context.jeopardy_daily_double}
      daily_double_member={@context.jeopardy_daily_double_member}
      max_wager={@context.jeopardy_daily_double_max_wager}
      wager_form={@context.daily_double_wager_form}
      button_class={@context.button_class}
    />
    """
  end

  defp experience(%{context: %{screen: :player_jeopardy_holding}} = assigns) do
    ~H"""
    <JeopardyComponents.player_holding />
    """
  end

  defp experience(%{context: %{screen: {:player_fastest_finger, state}}} = assigns) do
    assigns = assign(assigns, :state, state)

    ~H"""
    <FastestFingerComponents.player
      state={@state}
      party={@context.party}
      member={@context.current_member}
      result={@context.current_fast_result}
      gamepad_type={@context.gamepad_type}
      button_class={@context.button_class}
    />
    """
  end

  defp experience(%{context: %{screen: {:player_click_race, state}}} = assigns) do
    assigns = assign(assigns, :state, state)

    ~H"""
    <ClickRaceComponents.player
      state={@state}
      party={@context.party}
      member={@context.current_member}
      result={@context.current_race_result}
      gamepad_type={@context.gamepad_type}
      button_class={@context.button_class}
    />
    """
  end

  defp experience(%{context: %{screen: {:player_test_mode, state}}} = assigns) do
    assigns = assign(assigns, :state, state)

    ~H"""
    <TestModeComponents.player
      state={@state}
      party={@context.party}
      member={@context.current_member}
      gamepad_type={@context.gamepad_type}
      button_class={@context.button_class}
    />
    """
  end

  defp experience(%{context: %{screen: :player_holding}} = assigns) do
    ~H"""
    <GameComponents.player_holding delayed_start={false} />
    """
  end

  defp experience(assigns) do
    ~H"""
    <GameComponents.join_required party={@context.party} />
    """
  end

  defp screen(%{
         host?: false,
         current_member: %{},
         party: %{game_started: false, game_armed: false}
       }),
       do: :player_lobby

  defp screen(%{
         host?: true,
         host_mobile_mode: false,
         party: %{
           game_mode: "recently_knighted",
           battle_state: %{"winner_team" => winner_team}
         }
       })
       when is_binary(winner_team),
       do: :host_knight

  defp screen(%{
         host?: true,
         host_mobile_mode: true,
         party: %{game_started: false, game_armed: false}
       }),
       do: :host_remote_lobby

  defp screen(%{host?: true, party: %{game_started: false, game_armed: false}}), do: :host_lobby
  defp screen(%{host?: true, host_mobile_mode: true}), do: :host_remote
  defp screen(%{host?: true, party: %{game_mode: "jeopardy"}}), do: :host_jeopardy
  defp screen(%{host?: true, party: %{game_mode: "recently_knighted"}}), do: :host_knight
  defp screen(%{host?: true}), do: :host_standard

  defp screen(%{current_member: %{}, party: %{game_mode: "recently_knighted"}}),
    do: :player_knight

  defp screen(%{
         current_member: %{},
         party: %{game_mode: "jeopardy", game_armed: true, game_started: false}
       }),
       do: :player_jeopardy_holding

  defp screen(%{
         current_member: %{},
         party: %{game_mode: "jeopardy", game_started: true}
       }),
       do: :player_jeopardy

  defp screen(%{current_member: %{}, party: %{game_mode: "fastest_finger"}} = assigns),
    do: {:player_fastest_finger, fastest_finger_state(assigns)}

  defp screen(%{current_member: %{}, party: %{game_mode: "click_race"}} = assigns),
    do: {:player_click_race, click_race_state(assigns.party)}

  defp screen(%{current_member: %{}, party: %{game_mode: "test_mode"}} = assigns),
    do: {:player_test_mode, test_mode_state(assigns)}

  defp screen(%{current_member: %{}, party: %{game_armed: true}}), do: :player_holding
  defp screen(%{current_member: %{}}), do: :player_lobby
  defp screen(_assigns), do: :join_required

  defp fastest_finger_state(%{party: %{game_armed: true, started_at: started_at}})
       when not is_nil(started_at),
       do: :countdown

  defp fastest_finger_state(%{party: %{game_armed: true}}), do: :holding

  defp fastest_finger_state(%{party: %{game_started: true}, current_click_at: nil}),
    do: :active

  defp fastest_finger_state(%{current_fast_result: %{clicked_at: clicked_at}})
       when not is_nil(clicked_at),
       do: :result

  defp fastest_finger_state(_assigns), do: :lobby

  defp click_race_state(%{game_armed: true, started_at: started_at}) when not is_nil(started_at),
    do: :countdown

  defp click_race_state(%{game_armed: true}), do: :holding
  defp click_race_state(%{game_started: true}), do: :active
  defp click_race_state(_party), do: :lobby

  defp test_mode_state(%{party: %{game_armed: true}}), do: :holding
  defp test_mode_state(%{party: %{game_started: true}, current_click_at: nil}), do: :active
  defp test_mode_state(_assigns), do: :lobby

  defp identity_editable?(party), do: not party.game_started and not party.game_armed

  defp avatar_options(collection),
    do: Enum.map(Avatar.options(collection), fn {label, key, _path} -> {label, key} end)

  defp screen_classes(host?, host_mobile_mode, party, first_click, session) do
    [
      screen_background_class(host?, party, first_click),
      host? && "relative min-h-[calc(100vh-5rem)] px-2 py-2 sm:px-8 sm:py-14",
      host_mobile_mode &&
        "fixed inset-0 z-20 min-h-0 overflow-y-auto overscroll-contain bg-base-300 px-3 py-3",
      not host? && session.phase != "final_jeopardy" &&
        "player-game-screen fixed inset-0 z-20 flex flex-col overflow-hidden overscroll-none [touch-action:none]",
      not host? && session.phase == "final_jeopardy" &&
        "player-game-screen fixed inset-0 z-20 flex flex-col overflow-hidden"
    ]
  end

  defp screen_background_class(true, %{game_started: true, game_mode: "fastest_finger"}, nil),
    do: "bg-success text-success-content"

  defp screen_background_class(_host?, _party, _first_click), do: "bg-base-300"

  defp stage_classes(host?, host_mobile_mode) do
    [
      "mx-auto w-full max-w-4xl",
      host_mobile_mode && "max-w-xl pt-12",
      not host? && "player-game-stage min-h-0 flex-1"
    ]
  end

  defp content_frame_classes(host?, host_mobile_mode, party) do
    [
      "w-full",
      host? && not host_mobile_mode && party.game_mode != "jeopardy" &&
        "card border border-base-content/10 bg-base-100 shadow-2xl",
      not host? && "h-full min-h-0 overflow-hidden"
    ]
  end

  defp content_body_classes(host?, host_mobile_mode, party) do
    [
      "items-center justify-center",
      host? && not host_mobile_mode && party.game_mode != "jeopardy" &&
        "card-body p-2 sm:p-10",
      host? && not host_mobile_mode && party.game_mode == "jeopardy" && "p-0",
      host_mobile_mode && "w-full",
      not host? && "h-full min-h-0 overflow-hidden p-0"
    ]
  end

  defp button_color_class(color) do
    color_class =
      case color do
        "blue" -> "bg-blue-600 hover:bg-blue-500"
        "green" -> "bg-green-600 hover:bg-green-500"
        "purple" -> "bg-purple-600 hover:bg-purple-500"
        "orange" -> "bg-orange-600 hover:bg-orange-500"
        _ -> "bg-red-600 hover:bg-red-500"
      end

    "player-game-button grid w-full max-w-none aspect-square touch-manipulation place-items-center rounded-[2rem] #{color_class} text-white shadow-2xl transition hover:scale-[1.02] active:scale-95"
  end
end
