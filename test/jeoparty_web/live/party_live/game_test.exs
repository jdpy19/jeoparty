defmodule JeopartyWeb.PartyLive.GameTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts
  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games
  alias Jeoparty.Games.Question
  alias Jeoparty.Games.RecentlyKnighted
  alias Jeoparty.Games.ScoreEvent
  alias Jeoparty.Parties
  alias Jeoparty.Parties.Click
  alias Jeoparty.Repo
  alias JeopartyWeb.PartyLive.Jeopardy

  test "final winners include everyone tied for the highest score" do
    scores = [%{id: 1, score: 200}, %{id: 2, score: 700}, %{id: 3, score: 700}]
    assert Enum.map(Jeopardy.winners(scores), & &1.id) == [2, 3]
  end

  test "shows every fastest-finger result with milliseconds in real time", %{conn: conn} do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()

    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(first_player), party.code, "First Player")

    {:ok, _member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Second Player")

    party = prepare_and_start(party, host, "fastest_finger")

    {:ok, host_view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#fastest-finger-results")
    assert has_element?(host_view, "#fastest-finger-results-empty")

    click_as_player(conn, first_player, party)
    click_as_player(conn, second_player, party)

    html = render(host_view)

    assert has_element?(
             host_view,
             "#fastest-finger-result-list > div:nth-child(2)",
             "First Player"
           )

    assert has_element?(
             host_view,
             "#fastest-finger-result-list > div:nth-child(3)",
             "Second Player"
           )

    assert html =~ ~r/\d+\.\d{3}s/

    {:ok, _party} = Parties.end_round(Parties.get_party_by_code(party.code), host.id)
    _ = :sys.get_state(host_view.pid)

    assert has_element?(host_view, "#game-winner", "First Player")
    assert has_element?(host_view, "#fastest-finger-results[data-state='final']")
    assert has_element?(host_view, "#fastest-finger-result-list", "Second Player")
  end

  test "shows the player's click time with milliseconds", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()

    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    party = prepare_and_start(party, host, "fastest_finger")

    {:ok, player_view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    player_view
    |> element("#game-click-button")
    |> render_click()

    assert has_element?(player_view, "#player-click-time")
    assert render(player_view) =~ ~r/\d+\.\d{3}s/
  end

  test "player exit button navigates to the root page", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()

    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, player_view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(player_view, "#player-screen-header #exit-game-button[href='/']")

    assert has_element?(
             player_view,
             "#player-screen-header #player-header-profile #player-identity"
           )

    assert has_element?(
             player_view,
             "#player-screen-header #player-header-actions #player-scoreboard"
           )

    refute has_element?(player_view, "#player-mode-status")
    refute has_element?(player_view, "#leave-party-button")
  end

  test "recently knighted keeps visuals on the host display", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")
    party = prepare_and_start(party, host, "recently_knighted")

    {:ok, host_view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    {:ok, player_view, _html} =
      conn
      |> recycle()
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#knight-phaser-arena")
    refute has_element?(host_view, "#summon-dragon-button")
    assert has_element?(host_view, "#knight-phaser-arena[data-battle-state]")
    assert has_element?(host_view, "#knight-phaser-arena[data-map-id]")

    host_view |> element("#toggle-host-mobile-mode") |> render_click()
    assert has_element?(host_view, "#host-remote-controls #summon-dragon-button")

    assert has_element?(player_view, "#knight-controller")
    refute has_element?(player_view, "#knight-phaser-arena")
    refute has_element?(player_view, "#knight-arena")
  end

  test "recently knighted keeps final stats on the host display after the match closes", %{
    conn: conn
  } do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")

    battle_state =
      party
      |> Parties.list_members()
      |> RecentlyKnighted.new_state()
      |> Map.put("winner_team", "red")
      |> Map.put("status", "winner")

    party =
      Repo.update!(
        Ecto.Changeset.change(party,
          game_mode: "recently_knighted",
          game_started: false,
          game_armed: false,
          match_status: "complete",
          battle_state: battle_state
        )
      )

    {:ok, host_view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#knight-round-summary")
    assert has_element?(host_view, "#knight-host-winner", "Red team wins")
    assert has_element?(host_view, "#play-knight-again-button", "Play Again")
    refute has_element?(host_view, "#host-lobby-mode")

    host_view |> element("#play-knight-again-button") |> render_click()

    replayed_party = Parties.get_party_by_code(party.code)
    assert replayed_party.game_started
    assert replayed_party.match_status == "active"
    assert replayed_party.match_number == party.match_number + 1
    assert replayed_party.match_wins == %{}
    assert has_element?(host_view, "#knight-phaser-arena")
    refute has_element?(host_view, "#knight-round-summary")
  end

  test "host can play another knight round directly from the initial results screen", %{
    conn: conn
  } do
    host = user_fixture()
    red_player = user_fixture()
    blue_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _red_member} = Parties.join_party(Scope.for_user(red_player), party.code, "Red")
    {:ok, blue_member} = Parties.join_party(Scope.for_user(blue_player), party.code, "Blue")
    party = prepare_and_start(party, host, "recently_knighted")

    battle_state =
      party.battle_state
      |> put_in(["players", to_string(blue_member.id), "health"], 0)
      |> Map.put("winner_team", "red")
      |> Map.put("status", "winner")

    party = Repo.update!(Ecto.Changeset.change(party, battle_state: battle_state))

    {:ok, host_view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#knight-round-summary #play-knight-again-button")
    host_view |> element("#play-knight-again-button") |> render_click()

    replayed_party = Parties.get_party_by_code(party.code)
    assert replayed_party.game_started
    assert replayed_party.round_number == party.round_number + 1
    assert replayed_party.match_wins == %{"red" => 1}
    assert replayed_party.battle_state["winner_team"] == nil
    assert has_element?(host_view, "#knight-phaser-arena")
    refute has_element?(host_view, "#knight-round-summary")
  end

  test "knight stick movement and hold controls preserve their press phases", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")
    party = prepare_and_start(party, host, "recently_knighted")

    {:ok, player_view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    player_view
    |> render_hook("knight_input", %{
      "input" => "joystick",
      "x" => 0.8,
      "y" => 0.6,
      "phase" => "move"
    })

    assert Parties.member_for_user(party, player.id)
    assert knight_player_state(party, player.id)["x"] > 20
    assert knight_player_state(party, player.id)["y"] > 50

    player_view |> render_hook("knight_input", %{"input" => "b", "phase" => "down"})
    assert knight_player_state(party, player.id)["blocking"]

    player_view |> render_hook("knight_input", %{"input" => "b", "phase" => "up"})
    refute knight_player_state(party, player.id)["blocking"]

    player_view |> render_hook("knight_input", %{"input" => "y", "phase" => "down"})
    assert knight_player_state(party, player.id)["weapon"] == "bow"

    player_view |> render_hook("knight_input", %{"input" => "y", "phase" => "up"})
    assert knight_player_state(party, player.id)["weapon"] == "bow"

    player_view |> render_hook("knight_input", %{"input" => "a", "phase" => "down"})
    assert is_binary(knight_player_state(party, player.id)["bow_draw_started_at"])

    player_view |> render_hook("knight_input", %{"input" => "a", "phase" => "up"})
    refute knight_player_state(party, player.id)["bow_draw_started_at"]
    assert knight_player_state(party, player.id)["last_action"] == "attack"

    player_view |> render_hook("knight_input", %{"input" => "b", "phase" => "down"})

    player_view
    |> render_hook("knight_input", %{
      "input" => "joystick",
      "x" => -0.5,
      "y" => 0.5,
      "phase" => "move"
    })

    assert knight_player_state(party, player.id)["weapon"] == "bow"
    assert knight_player_state(party, player.id)["blocking"]

    player_view |> render_hook("knight_input", %{"input" => "b", "phase" => "up"})
    refute knight_player_state(party, player.id)["blocking"]
  end

  test "updates click-race standings and ranks in real time", %{conn: conn} do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()

    {:ok, second_player} =
      Accounts.update_user_profile(second_player, %{
        "username" => second_player.username,
        "avatar" => second_player.avatar,
        "button_color" => "green"
      })

    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    {:ok, first_member} =
      Parties.join_party(Scope.for_user(first_player), party.code, "First Player")

    {:ok, second_member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Second Player")

    party = prepare_and_start(party, host, "click_race")

    {:ok, host_view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#click-race-results")
    refute has_element?(host_view, "#game-join-required")
    refute has_element?(host_view, "#game-content-frame")
    Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))

    click_as_player(conn, first_player, party)
    click_as_player(conn, second_player, party, 2)

    assert_receive {:changed, party_id}, 500
    assert party_id == party.id
    _ = :sys.get_state(host_view.pid)

    assert has_element?(
             host_view,
             "#click_race_results-#{second_member.id}[data-rank='1'][data-clicks='2'][data-button-color='green']",
             "Second Player"
           )

    assert has_element?(
             host_view,
             "#click_race_results-#{second_member.id} [role='progressbar'][aria-valuemax='100'][aria-valuenow='2']"
           )

    assert has_element?(
             host_view,
             "#click_race_results-#{second_member.id}-progress-fill.bg-green-600"
           )

    assert has_element?(
             host_view,
             "#click_race_results-#{second_member.id} img[alt=\"Second Player's avatar\"]"
           )

    assert has_element?(
             host_view,
             "#click_race_results-#{first_member.id}[data-rank='2'][data-clicks='1']",
             "First Player"
           )
  end

  test "reveals fastest finger during countdown and penalizes an early click", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()

    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Parties.start_game(party, host.id, "fastest_finger")

    {:ok, player_view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    {:ok, host_view, _html} =
      conn
      |> recycle()
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(player_view, "#player-game-holding", "Waiting for GO!")
    refute has_element?(player_view, "#fast-finger-ready-button")
    refute has_element?(player_view, "#game-click-button")
    refute has_element?(host_view, "#host-game-controls")
    refute has_element?(host_view, "#game-holding #host-delayed-go-control")

    host_view |> element("#toggle-host-mobile-mode") |> render_click()
    assert_patch(host_view, ~p"/party/#{party.code}/game/remote")
    assert has_element?(host_view, "#host-remote-controls")
    assert has_element?(host_view, "#host-game-controls #host-delayed-go-control")
    refute has_element?(host_view, "#remote-start-countdown")

    host_view |> element("#host-game-controls #host-delayed-go-control") |> render_click()
    _ = :sys.get_state(player_view.pid)

    assert has_element?(
             host_view,
             "#remote-start-countdown #remote-start-timer[data-deadline-at-ms]"
           )

    assert has_element?(
             host_view,
             "#host-game-controls #host-delayed-go-control[disabled]"
           )

    host_view |> element("#exit-host-mobile-mode") |> render_click()
    assert_patch(host_view, ~p"/party/#{party.code}/game")
    refute has_element?(host_view, "#host-game-controls")

    assert has_element?(
             player_view,
             "#player-game-countdown.items-center.justify-center #fast-finger-ready-button"
           )

    refute has_element?(player_view, "#game-click-button")

    player_view |> element("#fast-finger-ready-button") |> render_click()
    assert has_element?(player_view, "#player-false-start", "False start")

    send(host_view.pid, :delayed_go)
    _ = render(host_view)

    assert has_element?(host_view, "#fast-finger-go-signal", "GO!")

    assert has_element?(
             player_view,
             "#player-active-click-stage.items-center.justify-center #game-click-button"
           )

    refute has_element?(player_view, "#player-game-holding")

    player_view |> element("#game-click-button") |> render_click()

    result =
      Parties.current_fastest_finger_result(Parties.get_party_by_code(party.code), player.id)

    assert is_integer(result.reaction_ms)
    assert result.false_start
    assert result.penalty_ms == 1_000
    assert result.reaction_ms >= 1_000
  end

  test "host can advance to the next queued game", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, party} = Parties.start_game(party, host.id, "fastest_finger")
    {:ok, party} = Parties.enqueue_game(party, host.id, "click_race")

    {:ok, display_view, _html} =
      conn |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    refute has_element?(display_view, "#host-game-controls")

    {:ok, host_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/game/remote")

    assert has_element?(host_view, "#host-game-controls #host-next-game-button", "Next game")
    host_view |> element("#host-next-game-button") |> render_click()

    next_party = Parties.get_party_by_code(party.code)
    assert next_party.game_armed
    assert next_party.game_mode == "click_race"
    assert next_party.game_queue == []
    refute has_element?(host_view, "#host-next-game-button")
  end

  test "reveals click race during countdown and penalizes an early click", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()

    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Early Clicker")
    {:ok, party} = Parties.start_game(party, host.id, "click_race")

    {:ok, player_view, _html} =
      conn |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    {:ok, display_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    refute has_element?(display_view, "#host-game-controls")

    {:ok, host_view, _html} =
      conn
      |> recycle()
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game/remote")

    assert has_element?(player_view, "#player-game-holding", "Waiting for GO!")
    refute has_element?(player_view, "#click-race-ready-button")
    refute has_element?(player_view, "#game-click-button")
    assert has_element?(host_view, "#host-game-controls #host-delayed-go-control")

    host_view |> element("#host-game-controls #host-delayed-go-control") |> render_click()
    _ = :sys.get_state(player_view.pid)
    assert has_element?(host_view, "#host-game-controls #host-delayed-go-control[disabled]")
    refute Parties.get_party_by_code(party.code).game_started

    assert has_element?(player_view, "#click-race-ready-button")
    refute has_element?(player_view, "#game-click-button")

    player_view |> element("#click-race-ready-button") |> render_click()
    assert has_element?(player_view, "#click-race-false-start", "False start · -10 clicks")
    assert Parties.member_for_user(party, player.id).round_clicks == -10

    send(host_view.pid, :delayed_go)
    _ = render(host_view)
    _ = :sys.get_state(player_view.pid)

    assert Parties.get_party_by_code(party.code).game_started
    assert Parties.member_for_user(party, player.id).round_clicks == -10

    assert has_element?(
             player_view,
             "#game-click-button[phx-hook='PlayerGameButton'][data-feedback-target='player-round-click-total']"
           )

    for _click <- 1..3 do
      player_view |> element("#game-click-button") |> render_click()
    end

    assert Parties.member_for_user(party, player.id).round_clicks == -7
  end

  test "click race shows finish placements until the host ends the round", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, party} = Parties.update_game_settings(party, host.id, %{"click_race_target" => "2"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, second_member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Player Two")

    party = prepare_and_start(party, host, "click_race")

    {:ok, host_view, _} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    {:ok, first_view, _} =
      conn |> recycle() |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    {:ok, second_view, _} =
      conn |> recycle() |> log_in_user(second_player) |> live(~p"/party/#{party.code}/game")

    for _ <- 1..2, do: first_view |> element("#game-click-button") |> render_click()
    assert has_element?(first_view, "#click-race-placement", "Winner")
    assert has_element?(host_view, "#click_race_results-#{member.id}-placement", "1st place")
    assert Parties.get_party_by_code(party.code).game_started
    assert {:error, _} = Parties.increment_click(party, player.id)

    for _ <- 1..2, do: second_view |> element("#game-click-button") |> render_click()
    assert has_element?(second_view, "#click-race-placement", "2nd place")

    assert has_element?(
             host_view,
             "#click_race_results-#{second_member.id}-placement",
             "2nd place"
           )

    assert has_element?(first_view, "#click-race-placement", "Winner")

    host_view |> element("#host-end-round-button") |> render_click()
    assert_redirect(host_view, ~p"/party/#{party.code}")
    assert has_element?(first_view, "#lobby-click-button")
    assert has_element?(second_view, "#lobby-click-button")
    refute Parties.get_party_by_code(party.code).game_started

    assert [%{winner_username: "Player One", winner_clicks: 2}] =
             Parties.list_round_history(party)
  end

  test "lobby clicker never creates gameplay input", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Lobby Player")

    {:ok, player_view, _html} =
      conn |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    player_view |> element("#lobby-click-button") |> render_click()

    assert Repo.aggregate(Click, :count) == 0
    updated_member = Parties.member_for_user(party, player.id)
    assert updated_member.clicks == member.clicks + 1
    assert updated_member.round_clicks == 0
  end

  test "shared game display does not render queue management", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    party = prepare_and_start(party, host, "click_race")

    {:ok, view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game")

    refute has_element?(view, "#game-queue")
    refute has_element?(view, "[id$='queue-controls']")
    refute has_element?(view, "[id$='queue-game-form']")
  end

  test "renders and accepts only the controller selected by the server", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Controller lab"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Input Tester")

    party =
      party
      |> Ecto.Changeset.change(
        game_mode: "test_mode",
        game_started: true,
        started_at: DateTime.utc_now()
      )
      |> Repo.update!()

    {:ok, player_view, _html} =
      conn |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))

    assert has_element?(player_view, "#game-click-button")
    refute has_element?(player_view, "#test-gamepad-selector")
    refute has_element?(player_view, ".gamepad-stylus")
    refute has_element?(player_view, ".gamepad-controller")
    refute has_element?(player_view, "#game-click-button-form")

    render_hook(player_view, "gamepad_input", %{"input" => "stylus"})

    refute_receive {:gamepad_input, _, _}, 50

    render_hook(player_view, "gamepad_input", %{"input" => "button"})

    assert_receive {:gamepad_input, party_id, %{gamepad: "Button", kind: "button"}}
    assert party_id == party.id
  end

  test "players can revise persistent identity while waiting", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Old Name")

    {:ok, player_view, _html} =
      conn |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    player_view |> element("#player-identity") |> render_click()

    assert has_element?(player_view, "#player-identity-editor")
    assert has_element?(player_view, "#player-profile-form select[name='user[button_color]']")
    refute has_element?(player_view, "#lobby-click-button")

    player_view
    |> form("#avatar-collection-form", avatar_collection: %{collection: "fruit_friends"})
    |> render_change()

    player_view
    |> form("#player-profile-form",
      user: %{username: "New Name", avatar: "banana_monkey", button_color: "green"}
    )
    |> render_submit()

    assert Parties.member_for_user(party, player.id).username == "New Name"
    assert Jeoparty.Accounts.get_user!(player.id).avatar == "banana_monkey"
    assert Jeoparty.Accounts.get_user!(player.id).button_color == "green"
  end

  test "selecting a jeopardy clue starts an armed game and activates player buzzers", %{
    conn: conn
  } do
    host = user_fixture()
    player = user_fixture()

    {:ok, player} =
      Accounts.update_user_profile(player, %{
        "username" => player.username,
        "avatar" => player.avatar,
        "button_color" => "green"
      })

    {:ok, deck} = published_jeopardy_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")

    {:ok, host_view, _html} =
      conn |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    {:ok, player_view, _html} =
      conn |> recycle() |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    assert has_element?(
             player_view,
             "#jeopardy-player-holding.jeopardy-slide",
             "Get ready for... Jeopardy!"
           )

    first_question =
      deck.categories
      |> Enum.flat_map(& &1.questions)
      |> List.first()

    host_view |> element("#jeopardy-question-#{first_question.id}") |> render_click()
    _ = :sys.get_state(player_view.pid)

    started_party = Parties.get_party_by_code(party.code)
    assert started_party.game_started
    refute started_party.game_armed

    session = Games.ensure_session(started_party) |> elem(1)

    if session.phase == "daily_double" do
      host_view |> element("#skip-jeopardy-question-button") |> render_click()

      regular_question =
        session.deck.categories
        |> Enum.flat_map(& &1.questions)
        |> Enum.find(&(&1.id not in Games.daily_double_question_ids(session)))

      host_view |> element("#jeopardy-question-#{regular_question.id}") |> render_click()
      _ = :sys.get_state(player_view.pid)
    end

    assert has_element?(player_view, "#game-click-button.bg-green-600", "Buzz!")
    refute has_element?(player_view, "#jeopardy-player-holding")
  end

  test "jeopardy remote orders clues by value even when loaded out of order" do
    category = %{questions: [%{point_value: 600}, %{point_value: 100}, %{point_value: 300}]}

    assert Enum.map(Jeopardy.questions(category), & &1.point_value) == [
             100,
             300,
             600
           ]
  end

  test "jeopardy broadcasts clues, accepts spoken-answer buzzes, and lets the host skip", %{
    conn: conn
  } do
    host = user_fixture()
    player = user_fixture()
    second_player = user_fixture()
    {:ok, deck} = published_jeopardy_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, _member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Player Two")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    party = prepare_and_start(party, host, "jeopardy")
    {:ok, session} = Games.ensure_session(party)
    picker = Enum.find(Parties.list_members(party), &(&1.id == session.clue_picker_member_id))
    daily_double_ids = Games.daily_double_question_ids(session)

    regular_question =
      session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id not in daily_double_ids))

    {:ok, host_view, _html} =
      conn |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#reveal-jeopardy-answer-button[disabled]")
    assert has_element?(host_view, "#skip-jeopardy-question-button[disabled]")

    {:ok, tv_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/tv")

    assert has_element?(tv_view, "#tv-game[data-game=jeopardy] #jeopardy-clue-grid")

    assert has_element?(
             tv_view,
             "#jeopardy-signature-#{member.id}[src^='data:image/png;base64,']"
           )

    assert has_element?(host_view, "#jeopardy-signature-#{member.id}")
    assert has_element?(tv_view, "div#jeopardy-question-#{regular_question.id}")
    refute has_element?(tv_view, "#tv-game [phx-click]")

    {:ok, remote_host_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    assert has_element?(remote_host_view, "#toggle-host-mobile-mode.host-remote-mode-button")
    remote_host_view |> element("#toggle-host-mobile-mode") |> render_click()
    assert_patch(remote_host_view, ~p"/party/#{party.code}/game/remote")
    assert has_element?(remote_host_view, "#host-remote-controls")

    for daily_double_id <- daily_double_ids do
      assert has_element?(
               remote_host_view,
               "#remote-jeopardy-question-#{daily_double_id}",
               "Daily Double"
             )

      assert has_element?(
               remote_host_view,
               "#remote-jeopardy-question-#{daily_double_id}[aria-label*='Daily Double']"
             )

      refute has_element?(
               tv_view,
               "#jeopardy-question-#{daily_double_id}[aria-label*='Daily Double']"
             )

      refute has_element?(tv_view, "#jeopardy-question-#{daily_double_id}", "Daily Double")
    end

    for category <- session.deck.categories do
      questions = Enum.sort_by(category.questions, & &1.point_value)

      questions
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.each(fn [first, second] ->
        assert has_element?(
                 remote_host_view,
                 "#remote-jeopardy-question-#{first.id} + #remote-jeopardy-question-#{second.id}"
               )
      end)
    end

    assert has_element?(host_view, "#jeopardy-clue-picker", picker.username)
    assert has_element?(remote_host_view, "#remote-jeopardy-clue-picker", picker.username)

    assert has_element?(
             remote_host_view,
             "#exit-host-mobile-mode"
           )

    refute has_element?(remote_host_view, "#app-navbar")
    refute has_element?(remote_host_view, "#host-screen-header")

    remote_host_view |> element("#exit-host-mobile-mode") |> render_click()
    assert_patch(remote_host_view, ~p"/party/#{party.code}/game")
    assert has_element?(remote_host_view, "#host-screen-header")
    remote_host_view |> element("#toggle-host-mobile-mode") |> render_click()
    assert_patch(remote_host_view, ~p"/party/#{party.code}/game/remote")

    {:ok, player_view, _html} =
      conn |> recycle() |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    {:ok, second_player_view, _html} =
      conn |> recycle() |> log_in_user(second_player) |> live(~p"/party/#{party.code}/game")

    assert has_element?(host_view, "#jeopardy-clue-grid > div[title='A very long category name']")
    assert has_element?(player_view, "#jeopardy-buzzer-waiting")
    refute has_element?(player_view, "#game-click-button")
    refute has_element?(player_view, "#jeopardy-current-clue")

    remote_host_view
    |> element("#remote-jeopardy-question-#{regular_question.id}")
    |> render_click()

    _ = :sys.get_state(player_view.pid)
    _ = :sys.get_state(second_player_view.pid)
    _ = :sys.get_state(remote_host_view.pid)
    _ = :sys.get_state(tv_view.pid)
    assert has_element?(tv_view, "#jeopardy-current-clue", regular_question.prompt)
    refute has_element?(tv_view, "#jeopardy-revealed-answer")

    assert has_element?(player_view, "#game-click-button", "Buzz!")
    assert has_element?(second_player_view, "#game-click-button", "Buzz!")
    refute has_element?(player_view, "#jeopardy-answer-form")
    refute has_element?(host_view, "#jeopardy-daily-double")
    assert has_element?(remote_host_view, "#remote-jeopardy-answer", regular_question.response)
    assert has_element?(host_view, "#reveal-jeopardy-answer-button", "Reveal answer")
    assert has_element?(host_view, "#skip-jeopardy-question-button", "Skip")

    player_view |> element("#game-click-button") |> render_click()
    second_player_view |> element("#game-click-button") |> render_click()
    _ = :sys.get_state(host_view.pid)
    _ = :sys.get_state(remote_host_view.pid)

    assert has_element?(player_view, "#game-click-button", "Buzz!")
    assert has_element?(second_player_view, "#game-click-button", "Buzz!")
    refute has_element?(second_player_view, "#jeopardy-answer-form")
    assert has_element?(host_view, "#jeopardy-first-buzzer", "Player One buzzed first")
    _ = :sys.get_state(tv_view.pid)
    assert has_element?(tv_view, "#jeopardy-first-buzzer", "Player One buzzed first")
    assert_push_event(host_view, "jeopardy-buzzed", %{})
    refute_push_event(host_view, "jeopardy-buzzed", %{}, 10)
    refute_push_event(remote_host_view, "jeopardy-buzzed", %{}, 10)
    assert has_element?(host_view, "#jeopardy-late-buzzers", "Player Two buzzed late")
    assert has_element?(host_view, "#correct-jeopardy-attempt-button", "Correct")
    assert has_element?(host_view, "#incorrect-jeopardy-attempt-button", "Incorrect")
    assert has_element?(remote_host_view, "#remote-first-buzzer", "Player One buzzed first")
    assert has_element?(remote_host_view, "#remote-late-buzzers", "Player Two buzzed late")

    remote_host_view
    |> element("#remote-incorrect-jeopardy-attempt-button")
    |> render_click()

    assert_push_event(tv_view, "jeopardy-result", %{result: "incorrect"}, 2_000)
    refute_push_event(remote_host_view, "jeopardy-result", %{}, 10)

    _ = :sys.get_state(host_view.pid)
    assert has_element?(host_view, "#jeopardy-buzzers-open")

    second_player_view |> element("#game-click-button") |> render_click()
    _ = :sys.get_state(host_view.pid)
    assert has_element?(host_view, "#jeopardy-first-buzzer")
    assert_push_event(host_view, "jeopardy-buzzed", %{})

    remote_host_view |> element("#remote-reveal-jeopardy-answer-button") |> render_click()

    _ = :sys.get_state(host_view.pid)
    _ = :sys.get_state(player_view.pid)
    _ = :sys.get_state(second_player_view.pid)

    assert has_element?(
             host_view,
             "#jeopardy-revealed-answer",
             regular_question.response
           )

    _ = :sys.get_state(tv_view.pid)
    assert has_element?(tv_view, "#jeopardy-revealed-answer", regular_question.response)

    assert has_element?(player_view, "#jeopardy-buzzer-closed")
    assert has_element?(second_player_view, "#jeopardy-buzzer-closed")
    refute has_element?(player_view, "#game-click-button")
    refute has_element?(second_player_view, "#game-click-button")

    send(remote_host_view.pid, {:return_to_jeopardy_board, regular_question.id})
    _ = :sys.get_state(remote_host_view.pid)
    _ = :sys.get_state(host_view.pid)
    assert has_element?(host_view, "#jeopardy-clue-grid")
  end

  test "TV receives a correct sound event when the host judges an answer", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, deck} = published_jeopardy_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    party = prepare_and_start(party, host, "jeopardy")
    {:ok, session} = Games.ensure_session(party)

    question =
      session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id not in Games.daily_double_question_ids(session)))

    {:ok, tv, _} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}/tv")

    {:ok, remote, _} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/game/remote")

    {:ok, player_view, _} =
      conn |> recycle() |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    remote |> element("#remote-jeopardy-question-#{question.id}") |> render_click()
    player_view |> element("#game-click-button") |> render_click()
    assert has_element?(remote, "#remote-correct-jeopardy-attempt-button")
    remote |> element("#remote-correct-jeopardy-attempt-button") |> render_click()
    assert_push_event(tv, "jeopardy-result", %{result: "correct"}, 2_000)
    refute_push_event(remote, "jeopardy-result", %{}, 10)
  end

  test "animates a Daily Double and lets the selected player wager", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    second_player = user_fixture()
    {:ok, deck} = published_jeopardy_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, second_member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Player Two")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    party = prepare_and_start(party, host, "jeopardy")
    {:ok, session} = Games.ensure_session(party)
    [daily_double_id | _] = Games.daily_double_question_ids(session)

    daily_double_question =
      session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id == daily_double_id))

    picker_member =
      if(session.clue_picker_member_id == member.id, do: member, else: second_member)

    Repo.insert!(%ScoreEvent{
      session_id: session.id,
      member_id: picker_member.id,
      amount: 750,
      reason: "test"
    })

    {:ok, host_view, _html} =
      conn |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    {:ok, tv_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/tv")

    {:ok, remote_host_view, _html} =
      conn
      |> recycle()
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/game/remote")

    assert has_element?(remote_host_view, "#host-remote-controls")

    {:ok, player_view, _html} =
      conn |> recycle() |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    {:ok, second_player_view, _html} =
      conn |> recycle() |> log_in_user(second_player) |> live(~p"/party/#{party.code}/game")

    host_view |> element("#jeopardy-question-#{daily_double_id}") |> render_click()
    assert_push_event(host_view, "daily-double-revealed", %{question_id: ^daily_double_id})
    assert_push_event(tv_view, "daily-double-revealed", %{question_id: ^daily_double_id}, 2_000)
    Parties.broadcast(party, :changed)
    _ = :sys.get_state(tv_view.pid)
    refute_push_event(tv_view, "daily-double-revealed", %{}, 10)
    _ = :sys.get_state(player_view.pid)
    _ = :sys.get_state(second_player_view.pid)
    _ = :sys.get_state(remote_host_view.pid)

    assert has_element?(host_view, "#jeopardy-daily-double-reveal", "Daily Double")
    assert has_element?(remote_host_view, "#remote-daily-double-wager-waiting")
    refute has_element?(remote_host_view, "#remote-daily-double-player-picker")

    {picker_view, other_view} =
      if picker_member.id == member.id,
        do: {player_view, second_player_view},
        else: {second_player_view, player_view}

    assert has_element?(picker_view, "#daily-double-wager-form")
    assert has_element?(picker_view, "#max-daily-double-wager", "Max")
    assert has_element?(other_view, "#daily-double-waiting")

    picker_view |> element("#max-daily-double-wager") |> render_click()

    assert Games.daily_double_max_wager(session, picker_member.id) == 750

    assert has_element?(
             picker_view,
             "#daily-double-wager-form input[name='daily_double[wager]'][value='750'][max='750']"
           )

    picker_view
    |> form("#daily-double-wager-form", daily_double: %{wager: "750"})
    |> render_submit()

    _ = :sys.get_state(host_view.pid)
    _ = :sys.get_state(tv_view.pid)
    _ = :sys.get_state(other_view.pid)
    _ = :sys.get_state(remote_host_view.pid)

    assert has_element?(host_view, "#jeopardy-current-clue")
    assert has_element?(tv_view, "#jeopardy-daily-double", "Wager: $750")
    assert has_element?(host_view, "#jeopardy-first-buzzer", picker_member.username)
    assert has_element?(other_view, "#daily-double-buzzers-locked")
    refute has_element?(other_view, "#game-click-button")

    host_view |> element("#correct-jeopardy-attempt-button") |> render_click()
    _ = :sys.get_state(host_view.pid)
    assert Enum.find(Games.session_scores(session), &(&1.id == picker_member.id)).score == 1500

    assert has_element?(
             host_view,
             "#jeopardy-revealed-answer",
             daily_double_question.response
           )

    send(host_view.pid, {:return_to_jeopardy_board, daily_double_question.id})
    _ = :sys.get_state(host_view.pid)
    assert has_element?(host_view, "#jeopardy-clue-grid")
  end

  test "players can submit a final wager and answer from their controllers", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    second_player = user_fixture()
    {:ok, deck} = published_jeopardy_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, second_member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Player Two")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    party = prepare_and_start(party, host, "jeopardy")
    {:ok, remote, _} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}/game/remote")
    {:ok, tv, _} = conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/tv")
    player_conn = conn |> recycle() |> log_in_user(player)
    {:ok, player_view, _} = live(player_conn, ~p"/party/#{party.code}/game")
    session = Games.current_session(party)

    Repo.insert!(%ScoreEvent{
      session_id: session.id,
      member_id: member.id,
      amount: -125,
      reason: "test"
    })

    Repo.insert!(%ScoreEvent{
      session_id: session.id,
      member_id: second_member.id,
      amount: -200,
      reason: "test"
    })

    remote |> element("#remote-begin-final-jeopardy-button") |> render_click()
    assert has_element?(player_view, "#final-response-form")
    assert has_element?(remote, "#remote-reveal-final-results[disabled]")
    assert has_element?(player_view, "#final-player-score", "-125")

    assert has_element?(
             player_view,
             "#final-response-form input[name='final_response[wager]'][max='0']"
           )

    player_view
    |> form("#final-response-form", final_response: %{answer: "Draft answer"})
    |> render_change()

    send(player_view.pid, :sync_jeopardy_player)
    _ = :sys.get_state(player_view.pid)
    assert has_element?(player_view, "#final-response-form textarea", "Draft answer")

    player_view
    |> form("#final-response-form", final_response: %{wager: "1"})
    |> render_change()

    assert has_element?(player_view, "#final-response-form textarea", "Draft answer")

    assert has_element?(
             player_view,
             "#final-response-form input[name='final_response[wager]'][value='1']"
           )

    player_view
    |> form("#final-response-form", final_response: %{answer: "My answer"})
    |> render_change()

    send(player_view.pid, :sync_jeopardy_player)
    _ = :sys.get_state(player_view.pid)

    assert has_element?(
             player_view,
             "#final-response-form input[name='final_response[wager]'][value='1']"
           )

    assert has_element?(player_view, "#final-response-form textarea", "My answer")
    player_view |> form("#final-response-form") |> render_submit()

    assert has_element?(player_view, "#final-response-error")

    player_view
    |> form("#final-response-form", final_response: %{wager: "0"})
    |> render_change()

    assert has_element?(player_view, "#final-response-form textarea", "My answer")
    player_view |> form("#final-response-form") |> render_submit()

    assert has_element?(player_view, "#final-response-submitted")
    assert has_element?(remote, "#remote-final-responses", "My answer")
    refute has_element?(tv, "#final-jeopardy-tv", "My answer")
    assert has_element?(remote, "#remote-reveal-final-results[disabled]")

    assert {:error, _} =
             Games.submit_final_response(party, player.id, %{
               "wager" => "0",
               "answer" => "Changed"
             })

    {:ok, reconnected, _} = live(player_conn, ~p"/party/#{party.code}/game")
    assert has_element?(reconnected, "#final-response-submitted")

    assert [%{member_id: id, answer: "My answer"}] =
             Games.final_responses(Games.current_session(party))

    assert id == member.id
    [%{id: response_id}] = Games.final_responses(Games.current_session(party))

    assert {:ok, second_response} =
             Games.submit_final_response(party, second_player.id, %{
               "wager" => "0",
               "answer" => "Another answer"
             })

    remote
    |> element(
      "#remote-final-responses button[phx-value-response-id='#{response_id}'][phx-value-result='correct']"
    )
    |> render_click()

    assert has_element?(remote, "#remote-reveal-final-results[disabled]")

    remote
    |> element(
      "#remote-final-responses button[phx-value-response-id='#{second_response.id}'][phx-value-result='incorrect']"
    )
    |> render_click()

    assert has_element?(remote, "#remote-reveal-final-results:not([disabled])")
    remote |> element("#remote-reveal-final-results") |> render_click()
    assert has_element?(tv, "#final-jeopardy-results", "My answer")
    assert has_element?(tv, "#final-jeopardy-results", "Player One")

    assert has_element?(
             tv,
             "#final-response-signature-#{member.id}[src^='data:image/png;base64,']"
           )

    assert has_element?(tv, "#final-jeopardy-results", "correct")
    assert has_element?(player_view, "#final-results-player")
    remote |> element("#remote-show-final-winner") |> render_click()
    assert has_element?(tv, "#final-jeopardy-winner #final-winner-#{member.id}", "Player One")
    assert has_element?(tv, "#final-winner-signature-#{member.id}[src^='data:image/png;base64,']")
    assert has_element?(tv, "#final-winner-#{member.id}", "-125 points")
    assert has_element?(tv, "#final-standings #final_standings-#{member.id}", "Player One")
    assert has_element?(tv, "#final-standings #final_standings-#{second_member.id}", "Player Two")

    assert has_element?(
             tv,
             "#final-standings #final_standings-#{second_member.id}",
             "-200 points"
           )

    assert has_element?(remote, "#remote-finish-jeopardy")
    remote |> element("#remote-finish-jeopardy") |> render_click()
    assert has_element?(tv, "#tv-lobby")
    assert has_element?(player_view, "#lobby-click-button")
  end

  test "TV waits for the host to initialize a quiz and keeps the final response private", %{
    conn: conn
  } do
    host = user_fixture()
    {:ok, deck} = published_jeopardy_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    party = prepare_and_start(party, host, "jeopardy")
    host_conn = log_in_user(conn, host)

    assert is_nil(Games.current_session(party))
    {:ok, tv, _} = live(host_conn, ~p"/party/#{party.code}/tv")
    assert has_element?(tv, "#tv-game-loading")
    assert is_nil(Games.current_session(party))

    {:ok, remote, _} = live(host_conn, ~p"/party/#{party.code}/game/remote")
    assert has_element?(remote, "#remote-jeopardy-board")
    assert has_element?(remote, "#remote-begin-final-jeopardy-button[data-confirm]")
    refute has_element?(remote, "#host-end-round-button")
    refute has_element?(remote, "#host-game-view")
    send(tv.pid, :retry_session)
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#jeopardy-clue-grid")

    remote |> element("#remote-begin-final-jeopardy-button") |> render_click()
    assert has_element?(remote, "#remote-final-jeopardy-controls")
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#final-jeopardy-tv", "Final clue")
    assert has_element?(tv, "#final-jeopardy-music[autoplay][loop]:not([controls])")
    refute has_element?(tv, "#final-jeopardy-tv", "Final response")
    refute has_element?(tv, "#tv-game [phx-click]")
    refute has_element?(remote, "#host-end-round-button")
    {:ok, _} = Parties.end_round(party, host.id)
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#tv-lobby")
    refute has_element?(tv, "#final-jeopardy-music")
  end

  defp click_as_player(conn, player, party, click_count \\ 1) do
    {:ok, player_view, _html} =
      conn
      |> recycle()
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    for _click <- 1..click_count do
      player_view
      |> element("#game-click-button")
      |> render_click()
    end
  end

  defp prepare_and_start(party, host, mode) do
    {:ok, party} = Parties.start_game(party, host.id, mode)
    {:ok, party} = Parties.go_game(party, host.id)
    party
  end

  defp knight_player_state(party, user_id) do
    party = Parties.get_party_by_code(party.code)
    member = Parties.member_for_user(party, user_id)
    party.battle_state["players"][to_string(member.id)]
  end

  defp published_jeopardy_deck(host) do
    {:ok, deck} =
      Games.create_deck(Scope.for_user(host), %{
        "name" => "Live board",
        "final_prompt" => "Final clue",
        "final_response" => "Final response"
      })

    for category_position <- 1..6 do
      category_name =
        if category_position == 1,
          do: "A very long category name",
          else: "Category #{category_position}"

      {:ok, category} =
        Games.add_category(deck, %{name: category_name, position: category_position})

      for {point_value, question_position} <- Enum.with_index(Question.point_values(), 1) do
        {:ok, _question} =
          Games.add_question(category, %{
            prompt: "Clue #{category_position}-#{question_position}",
            response: "Response #{category_position}-#{question_position}",
            point_value: point_value,
            position: question_position
          })
      end
    end

    Games.publish_deck(deck)
  end
end
