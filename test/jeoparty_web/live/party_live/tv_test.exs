defmodule JeopartyWeb.PartyLive.TVTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Parties

  test "only the host can access the TV and login returns the host to the display", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    path = ~p"/party/#{party.code}/tv"

    assert {:error, {:live_redirect, %{to: "/party"}}} = live(log_in_user(conn, player), path)
    conn = get(conn, path)
    assert redirected_to(conn) == ~p"/users/log-in"
    {token, _} = generate_user_magic_link_token(host)
    conn = post(conn, ~p"/users/log-in", %{"user" => %{"token" => token}})
    assert redirected_to(conn) == path
    {:ok, tv, _} = live(conn, path)
    assert has_element?(tv, "#tv-lobby")
    assert has_element?(tv, "#test-tv-sound[phx-hook=TestTVSound]")
    refute has_element?(tv, "#app-navbar")
  end

  test "lobby updates live and the host remote switches TV to gameplay and back", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _party} = Parties.enqueue_game(party, host.id, "click_race")
    host_conn = log_in_user(conn, host)
    {:ok, lobby, _} = live(host_conn, ~p"/party/#{party.code}")

    assert has_element?(
             lobby,
             "#open-tv-display[href='/party/#{party.code}/tv'][target='_blank']"
           )

    assert has_element?(lobby, "#open-host-remote[href='/party/#{party.code}/game/remote']")
    {:ok, tv, _} = live(host_conn, ~p"/party/#{party.code}/tv")
    {:ok, remote, _} = live(host_conn, ~p"/party/#{party.code}/game/remote")
    assert has_element?(tv, "#tv-party-qr svg")
    assert has_element?(tv, "#tv-party-code", party.code)
    assert has_element?(tv, "#leaderboard-card")
    assert has_element?(tv, "#lobby-members-empty")
    assert has_element?(remote, "#remote-prepare-game")
    remote |> element("#remote-test-tv-sound") |> render_click()
    assert_push_event(tv, "test-tv-sound", %{})

    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#lobby-member-count", "1")
    assert has_element?(tv, "#lobby-members", "Player One")
    remote |> element("#remote-prepare-game") |> render_click()
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#tv-game[data-game=click_race]")

    assert has_element?(
             tv,
             "#tv-game-instructions",
             "Wait for GO, then tap to reach the target first."
           )

    refute has_element?(tv, "#tv-lobby")
    remote |> element("#remote-return-to-lobby") |> render_click()
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#tv-lobby")
    assert has_element?(remote, "#remote-prepare-game")
    remote |> element("#remote-prepare-game") |> render_click()
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#tv-game[data-game=click_race]")
    refute has_element?(tv, "#host-delayed-go-button")
    render_click(tv, "go_game", %{})
    assert Parties.get_party_by_code(party.code).game_armed

    remote |> element("#host-delayed-go-control") |> render_click()
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#game-holding", "Get ready, get set....")
    send(remote.pid, :delayed_go)
    _ = :sys.get_state(remote.pid)
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#click-race-results[data-state=live]")
    assert has_element?(tv, "#click-race-results", "Player One")
    Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))
    {:ok, _} = Parties.increment_click(Parties.get_party_by_code(party.code), player.id)
    assert_receive {:changed, party_id}, 500
    assert party_id == party.id
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#click-race-result-list [data-clicks='1']")
    remote |> element("#host-end-round-button") |> render_click()
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#tv-lobby")
    assert has_element?(tv, "#member-clicks-#{member.id}", "1 clicks")
    refute has_element?(tv, "#tv-game")
    assert has_element?(remote, "#remote-prepare-game")
  end

  test "fastest finger shows instructions on the TV", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Game night"})
    {:ok, party} = Parties.start_game(party, host.id, "fastest_finger")
    {:ok, tv, _} = live(log_in_user(conn, host), ~p"/party/#{party.code}/tv")
    {:ok, remote, _} = live(log_in_user(conn, host), ~p"/party/#{party.code}/game/remote")

    assert has_element?(tv, "#tv-game-instructions", "Wait for GO, then tap as fast as you can.")
    assert has_element?(tv, "#game-holding", "Everyone ready?")
    remote |> element("#host-delayed-go-control") |> render_click()
    _ = :sys.get_state(tv.pid)
    assert has_element?(tv, "#game-holding", "Get ready, get set....")
  end

  test "already running Recently Knighted appears on the TV without controls", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Game night"})
    {:ok, _} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, tv, _} = live(log_in_user(conn, host), ~p"/party/#{party.code}/tv")
    assert has_element?(tv, "#knight-phaser-arena[data-battle-state]")
    refute has_element?(tv, "#summon-dragon-button")
    refute has_element?(tv, "#play-knight-again-button")
  end
end
