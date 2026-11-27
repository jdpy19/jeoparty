defmodule JeopartyWeb.PartyLive.ShowTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games.Deck
  alias Jeoparty.Parties
  alias Jeoparty.Parties.Round
  alias Jeoparty.Repo

  test "each queued jeopardy game keeps its selected deck without changing the active game", %{
    conn: conn
  } do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    first = Repo.insert!(%Deck{name: "First board", host_id: host.id, status: "published"})
    second = Repo.insert!(%Deck{name: "Second board", host_id: host.id, status: "published"})
    {:ok, view, _} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}")

    view
    |> form("#queue-game-form")
    |> render_change(game: %{game_mode: "jeopardy", deck_id: to_string(first.id)})

    assert is_nil(Parties.get_party_by_code(party.code).game_deck_id)
    Parties.broadcast(party, :changed)

    assert has_element?(
             view,
             "#queue-game-form select[name='game[deck_id]'] option[value='#{first.id}'][selected]"
           )

    view
    |> form("#queue-game-form", game: %{game_mode: "jeopardy", deck_id: first.id})
    |> render_submit()

    view
    |> form("#queue-game-form", game: %{game_mode: "jeopardy", deck_id: second.id})
    |> render_submit()

    assert has_element?(view, "#game-queue", "First board")
    assert has_element?(view, "#game-queue", "Second board")
    assert is_nil(Parties.get_party_by_code(party.code).game_deck_id)

    view |> element("#prepare-next-game-button") |> render_click()
    prepared = Parties.get_party_by_code(party.code)
    assert prepared.game_deck_id == first.id
    assert prepared.game_armed
    assert {:ok, skipped} = Parties.skip_to_next_game(prepared, host.id)
    assert skipped.game_deck_id == second.id
  end

  test "leaderboard includes all players ordered by rounds won", %{conn: conn} do
    host = user_fixture()
    player_one = user_fixture()
    player_two = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, first} = Parties.join_party(Scope.for_user(player_one), party.code, "Alice")
    {:ok, second} = Parties.join_party(Scope.for_user(player_two), party.code, "Zoe")

    {:ok, view, _} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}")
    assert has_element?(view, "#lobby-members #members-#{first.id} + #members-#{second.id}")
    assert has_element?(view, "#member-clicks-#{first.id}", "0 clicks")
    assert {:ok, _} = Parties.increment_lobby_click(party, player_two.id)
    Parties.broadcast(party, :changed)
    assert has_element?(view, "#lobby-members #members-#{second.id} + #members-#{first.id}")
    assert {:ok, _} = Parties.increment_lobby_click(party, player_one.id)
    assert {:ok, _} = Parties.increment_lobby_click(party, player_one.id)
    Parties.broadcast(party, :changed)
    assert has_element?(view, "#member-clicks-#{first.id}", "2 clicks")
    assert has_element?(view, "#lobby-members #members-#{first.id} + #members-#{second.id}")

    now = DateTime.utc_now()

    Repo.insert!(%Round{
      party_id: party.id,
      round_number: 1,
      game_mode: "click_race",
      started_at: now,
      ended_at: now,
      winner_member_id: second.id
    })

    Parties.broadcast(party, :changed)

    assert has_element?(view, "#lobby-members #members-#{second.id} + #members-#{first.id}")
    assert has_element?(view, "#members-#{second.id}", "1")
    assert has_element?(view, "#members-#{first.id}", "0")
  end

  test "lobby members update as players join and leave", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    {:ok, view, _html} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}")
    assert has_element?(view, "#lobby-members-empty")
    assert has_element?(view, "#lobby-member-count", "0")

    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    assert has_element?(view, "#lobby-members #members-#{member.id}", "Player One")
    assert has_element?(view, "#lobby-member-count", "1")

    {:ok, _} = Parties.leave_party(party, player.id)
    refute has_element?(view, "#lobby-members #members-#{member.id}")
    assert has_element?(view, "#lobby-member-count", "0")
  end

  test "host builds and manages the game queue from the party page", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    {:ok, view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}")

    assert has_element?(view, "#active-game-card[class*='lg:row-start-1']")
    assert has_element?(view, "#host-controls[class*='lg:row-start-2']")

    assert has_element?(
             view,
             "#game-queue-card[class*='lg:col-start-1'][class*='lg:row-start-3']"
           )

    assert has_element?(
             view,
             "#leaderboard-card[class*='lg:col-start-2'][class*='lg:row-start-3']"
           )

    refute has_element?(view, "#queue-game-form select[name='game[deck_id]']")

    view
    |> form("#queue-game-form")
    |> render_change(game: %{game_mode: "jeopardy"})

    assert has_element?(view, "#queue-game-form select[name='game[deck_id]']")

    view
    |> form("#queue-game-form", game: %{game_mode: "click_race"})
    |> render_submit()

    view
    |> form("#queue-game-form", game: %{game_mode: "fastest_finger"})
    |> render_submit()

    assert has_element?(view, "#game-queue", "Click race")
    assert has_element?(view, "#game-queue", "Fastest finger")
    assert has_element?(view, "#game-queue-count", "2 queued")
    assert has_element?(view, "#active-game-card", "On deck")
    assert has_element?(view, "#active-game-mode", "Click race")

    view |> element("#remove-queued-game-1") |> render_click()
    assert Parties.get_party_by_code(party.code).game_queue == ["click_race"]

    view |> element("#prepare-next-game-button") |> render_click()

    prepared_party = Parties.get_party_by_code(party.code)
    assert prepared_party.game_armed
    assert prepared_party.game_mode == "click_race"
    assert prepared_party.game_queue == []
    assert has_element?(view, "#active-game-card")
    assert has_element?(view, "#active-game-mode", "Click race")
    assert has_element?(view, "#active-game-card #open-game-screen-link", "Let’s get started!")
    refute has_element?(view, "#lobby-controls #open-game-screen-link")
    assert has_element?(view, "#cancel-game-button")

    view
    |> form("#queue-game-form", game: %{game_mode: "fastest_finger"})
    |> render_submit()

    assert has_element?(view, "#skip-to-next-game-button")

    view |> element("#skip-to-next-game-button") |> render_click()

    skipped_party = Parties.get_party_by_code(party.code)
    assert skipped_party.game_armed
    assert skipped_party.game_mode == "fastest_finger"
    assert skipped_party.game_queue == []
  end

  test "lets the host start the game that is on deck", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, party} = Parties.enqueue_game(party, host.id, "click_race")

    {:ok, view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}")

    assert has_element?(view, "#active-game-card", "On deck")
    assert has_element?(view, "#active-game-card #open-game-screen-link.bg-success")
    refute has_element?(view, "#lobby-controls #open-game-screen-link")
    view |> element("#open-game-screen-link") |> render_click()

    assert_redirect(view, ~p"/party/#{party.code}/game")
    prepared_party = Parties.get_party_by_code(party.code)
    assert prepared_party.game_armed
    assert prepared_party.game_mode == "click_race"
  end

  test "canceling a game returns every game screen to lobby mode", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, _party} = Parties.go_game(party, host.id)

    {:ok, player_view, _html} =
      conn |> log_in_user(player) |> live(~p"/party/#{party.code}/game")

    {:ok, host_game_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}/game")

    {:ok, host_lobby_view, _html} =
      conn |> recycle() |> log_in_user(host) |> live(~p"/party/#{party.code}")

    assert has_element?(player_view, "#knight-player-view")
    refute has_element?(host_game_view, "#host-lobby-mode")

    host_lobby_view |> element("#cancel-game-button") |> render_click()
    _ = :sys.get_state(player_view.pid)
    _ = :sys.get_state(host_game_view.pid)

    assert has_element?(player_view, "#game-player-waiting #lobby-click-button")
    refute has_element?(player_view, "#knight-player-view")
    assert has_element?(host_game_view, "#host-lobby-mode")
  end

  test "host can open and close the mobile QR code from the party code", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    {:ok, view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}")

    assert has_element?(
             view,
             "#party-qr[class*='hidden'] svg[viewBox='0 0 200 200'][preserveAspectRatio='xMidYMid meet']"
           )

    assert has_element?(view, "#mobile-party-code-qr-trigger[class*='sm:hidden']")

    assert has_element?(
             view,
             "#copy-party-invite-link[href$='/party/#{party.code}/join?party_code=#{party.code}']",
             "Copy link"
           )

    refute has_element?(view, "#mobile-party-qr-modal")

    view |> element("#mobile-party-code-qr-trigger") |> render_click()

    assert has_element?(
             view,
             "#mobile-party-qr-modal[aria-label='Close party QR code'] svg[viewBox='0 0 200 200']"
           )

    view |> element("#mobile-party-qr-modal") |> render_click()

    refute has_element?(view, "#mobile-party-qr-modal")
  end
end
