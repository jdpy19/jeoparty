defmodule JeopartyWeb.PartyLive.CategoryProposalLiveTest do
  use JeopartyWeb.ConnCase

  import Jeoparty.AccountsFixtures
  import Jeoparty.DeckGenerationFixtures
  import Phoenix.LiveViewTest

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games
  alias Jeoparty.Games.DeckGenerator
  alias Jeoparty.Parties

  test "players propose categories and the host sees who submitted them", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    host_conn = log_in_user(conn, host)
    {:ok, party_view, _} = live(host_conn, ~p"/party/#{party.code}")
    refute has_element?(party_view, "#category-proposals-card")
    {:ok, settings_view, _} = live(host_conn, ~p"/party/#{party.code}/settings")

    {:ok, host_view, _} =
      settings_view
      |> element("#category-proposals-link")
      |> render_click()
      |> follow_redirect(host_conn)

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

    assert {:error, {:live_redirect, %{to: _}}} =
             conn
             |> recycle()
             |> log_in_user(player)
             |> live(~p"/party/#{party.code}/settings/categories")

    {:ok, _} = Parties.start_game(party, host.id, "click_race")

    assert {:error, :not_available} =
             Parties.propose_category(Scope.for_user(player), party, %{"category" => "No"})
  end

  test "host generates asynchronously and selects a published deck for the party", %{conn: conn} do
    host = user_fixture()
    player = user_fixture()
    scope = Scope.for_user(host)
    {:ok, party} = Parties.create_party(scope, %{"name" => "Quiz night"})
    {:ok, _} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, view, _} = live(log_in_user(conn, host), ~p"/party/#{party.code}/settings/categories")
    assert has_element?(view, "#generate-proposed-deck[disabled]")

    {:ok, proposal} =
      Parties.propose_category(Scope.for_user(player), party, %{"category" => "Space"})

    _ = :sys.get_state(view.pid)
    refute has_element?(view, "#generate-proposed-deck[disabled]")

    Req.Test.set_req_test_to_shared()
    test_pid = self()

    Req.Test.stub(DeckGenerator, fn conn ->
      send(test_pid, {:generation_started, self()})

      receive do
        :complete_generation ->
          Req.Test.json(conn, generated_response(generated_deck_payload([proposal.id])))
      end
    end)

    view |> element("#generate-proposed-deck") |> render_click()
    assert_receive {:generation_started, generator}, 1_000
    assert has_element?(view, "#generate-proposed-deck[disabled]", "Generating deck")
    send(generator, :complete_generation)
    render_async(view)

    assert has_element?(view, "#generated-deck", "Party Trivia")
    refute has_element?(view, "#category-proposals", "Space")
    assert has_element?(view, "#generate-proposed-deck[disabled]")
    assert [deck] = Games.list_published_decks(scope)
    assert has_element?(view, "#review-generated-deck[href='/decks/#{deck.id}']")
    view |> element("#use-generated-deck") |> render_click()
    assert has_element?(view, "#generated-deck-selected")
    assert Parties.get_party_by_code(party.code).game_deck_id == deck.id
  end
end
