defmodule JeopartyWeb.PartyLive.IndexTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts
  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Parties

  test "defaults the join form to the user's current name", %{conn: conn} do
    user = user_fixture()

    {:ok, user} =
      Accounts.update_user_profile(user, %{
        "username" => "Quiz Master",
        "avatar" => user.avatar,
        "button_color" => user.button_color
      })

    {:ok, view, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/")

    assert has_element?(view, "#join_username[value='Quiz Master']")
  end

  test "prefers the player's last used party name", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Table Captain")
    {:ok, :left} = Parties.leave_party(party, player.id)

    {:ok, view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/")

    assert has_element?(view, "#join_username[value='Table Captain']")
  end

  test "a player can leave their active party", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Parties.start_game(party, host.id, "click_race")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, _member} = Parties.increment_click(party, player.id)
    {:ok, _member} = Parties.increment_click(party, player.id)
    {:ok, party} = Parties.end_round(party, host.id)

    {:ok, view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/")

    assert has_element?(view, "#leave-active-party-button", "Leave party")

    view
    |> element("#leave-active-party-button")
    |> render_click()

    refute Parties.member_for_user(party, player.id)
    assert Parties.get_party_by_code(party.code)
    refute has_element?(view, "#leave-active-party-button")
    assert has_element?(view, "#create-party-form")
    assert has_element?(view, "#party_history-#{party.id}[data-clicks='2'][data-wins='1']")
    assert has_element?(view, "#rejoin-party-#{party.id}", "Rejoin party")

    view
    |> element("#rejoin-party-#{party.id}")
    |> render_click()

    assert_redirect(view, ~p"/party/#{party.code}/game")
    assert Parties.member_for_user(party, player.id)
  end

  test "a host can close the party for everyone", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, player_view, _html} =
      conn
      |> log_in_user(player)
      |> live(~p"/party/#{party.code}/game")

    {:ok, host_view, _html} =
      conn
      |> recycle()
      |> log_in_user(host)
      |> live(~p"/")

    assert has_element?(host_view, "#leave-active-party-button", "Close party")

    host_view
    |> element("#leave-active-party-button")
    |> render_click()

    refute Parties.get_party_by_code(party.code)
    archived_party = Parties.get_party_by_code_including_history(party.code)
    assert archived_party.closed_at
    refute Parties.member_for_user(archived_party, player.id)
    assert_redirect(player_view, ~p"/")
    refute has_element?(host_view, "#leave-active-party-button")
    assert has_element?(host_view, "#rejoin-party-#{party.id}", "Reopen party")

    host_view
    |> element("#rejoin-party-#{party.id}")
    |> render_click()

    assert_redirect(host_view, ~p"/party/#{party.code}")
    assert Parties.get_party_by_code(party.code)

    {:ok, player_history_view, _html} =
      conn
      |> recycle()
      |> log_in_user(player)
      |> live(~p"/")

    assert has_element?(player_history_view, "#rejoin-party-#{party.id}", "Rejoin party")

    player_history_view
    |> element("#rejoin-party-#{party.id}")
    |> render_click()

    assert_redirect(player_history_view, ~p"/party/#{party.code}/game")
    assert Parties.member_for_user(party, player.id)
  end
end
