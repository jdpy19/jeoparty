defmodule JeopartyWeb.PartyLive.SettingsTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Parties

  test "host changes the click target", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    {:ok, view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/settings")

    view
    |> form("#game-settings-form", party: %{click_race_target: 25})
    |> render_submit()

    party = Parties.get_party_by_code(party.code)
    assert party.click_race_target == 25
    refute has_element?(view, "#game-queue")
  end

  test "host can ban a player and later unban them", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, view, _html} =
      conn
      |> log_in_user(host)
      |> live(~p"/party/#{party.code}/settings")

    {:ok, player_view, _html} =
      conn
      |> recycle()
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    assert has_element?(view, "#party-members")
    assert has_element?(view, "#player-count", "1 players")
    assert has_element?(view, "#kick-button-#{member.id}")

    view
    |> element("#kick-button-#{member.id}")
    |> render_click()

    refute has_element?(view, "#kick-button-#{member.id}")
    assert has_element?(view, "#party-members-empty")
    assert has_element?(view, "#banned-player-roster")
    assert has_element?(view, "#banned-player-count", "1 banned")
    assert has_element?(view, "#unban-button-#{member.id}")

    assert_redirect(player_view, ~p"/party")

    view
    |> element("#unban-button-#{member.id}")
    |> render_click()

    refute has_element?(view, "#banned-player-roster")

    assert {:ok, _member} =
             Parties.join_party(Scope.for_user(player), party.code, "Player One")
  end

  test "players cannot open party game settings", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    assert {:error, {:live_redirect, %{to: path, flash: flash}}} =
             conn
             |> log_in_user(player)
             |> live(~p"/party/#{party.code}/settings")

    assert path == ~p"/party/#{party.code}"
    assert flash["error"] == "Only the host can change game settings."
  end
end
