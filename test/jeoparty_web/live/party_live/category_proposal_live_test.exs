defmodule JeopartyWeb.PartyLive.CategoryProposalLiveTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Parties

  test "players propose categories and the host sees who submitted them", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, host_view, _} = conn |> log_in_user(host) |> live(~p"/party/#{party.code}")
    player_conn = conn |> recycle() |> log_in_user(player)
    {:ok, player_view, _} = live(player_conn, ~p"/party/#{party.code}/game")
    assert has_element?(player_view, "#propose-category-link")

    {:ok, form_view, _} =
      player_view
      |> element("#propose-category-link")
      |> render_click()
      |> follow_redirect(player_conn)

    form_view
    |> form("#category-proposal-form", category_proposal: %{category: String.duplicate("a", 201)})
    |> render_submit()

    assert has_element?(form_view, "#category-proposal-form", "should be at most 200 character")

    form_view
    |> form("#category-proposal-form", category_proposal: %{category: "Movie monsters"})
    |> render_submit()

    assert_redirect(form_view, ~p"/party/#{party.code}/game")
    assert has_element?(host_view, "#category-proposals", "Movie monsters")
    assert has_element?(host_view, "#category-proposals", "Player One")
  end

  test "only active lobby members can propose", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    outsider = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    assert {:error, :not_available} =
             Parties.propose_category(Scope.for_user(outsider), party, %{"category" => "No"})

    assert {:error, {:live_redirect, %{to: "/party"}}} =
             conn |> log_in_user(outsider) |> live(~p"/party/#{party.code}/categories/new")

    {:ok, _} = Parties.start_game(party, host.id, "click_race")

    assert {:error, :not_available} =
             Parties.propose_category(Scope.for_user(player), party, %{"category" => "No"})
  end
end
