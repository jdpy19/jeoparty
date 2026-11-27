defmodule Jeoparty.DeckGeneratorTest do
  use Jeoparty.DataCase, async: true

  import Jeoparty.AccountsFixtures
  import Jeoparty.DeckGenerationFixtures

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games
  alias Jeoparty.Games.{DeckGenerator, Question}
  alias Jeoparty.Parties

  setup do
    host = user_fixture()
    player = user_fixture()
    scope = Scope.for_user(host)
    {:ok, party} = Parties.create_party(scope, %{"name" => "Quiz night"})
    {:ok, _} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, proposal} =
      Parties.propose_category(Scope.for_user(player), party, %{"category" => "Space"})

    %{scope: scope, party: party, player: player, proposal: proposal}
  end

  test "uses Responses structured outputs and saves a complete playable deck", %{
    scope: scope,
    party: party,
    proposal: proposal
  } do
    Req.Test.stub(DeckGenerator, fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/v1/responses"
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer test-key"]
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      request = Jason.decode!(body)
      assert request["model"] == "gpt-5-mini"
      assert request["store"] == false

      assert Jason.decode!(request["input"]) == %{
               "proposed_categories" => [%{"proposal_id" => proposal.id, "topic" => "Space"}],
               "previously_used_categories" => []
             }

      format = get_in(request, ["text", "format"])
      assert format["type"] == "json_schema"
      assert format["strict"] == true
      assert get_in(format, ["schema", "properties", "categories", "minItems"]) == 6

      assert get_in(format, [
               "schema",
               "properties",
               "categories",
               "items",
               "properties",
               "questions",
               "maxItems"
             ]) == 6

      Req.Test.json(conn, generated_response(generated_deck_payload([proposal.id])))
    end)

    assert {:ok, deck} = DeckGenerator.generate(scope, party.code)
    assert deck.host_id == scope.user.id
    assert deck.status == "published"
    assert Games.valid_deck?(deck)
    assert [_, _, _, _, _, _] = deck.categories

    assert Enum.all?(deck.categories, fn category ->
             Enum.map(category.questions, & &1.point_value) == Question.point_values()
           end)

    assert deck.final_response == "Mars"
    assert Parties.list_category_proposals(party) == []
    assert Parties.list_consumed_category_names(party) == ["Space"]
    consumed = Jeoparty.Repo.get!(Jeoparty.Parties.CategoryProposal, proposal.id)
    assert consumed.consumed_deck_id == deck.id
    assert consumed.consumed_at
    {:ok, updated_party} = Games.select_deck(party, scope.user.id, deck.id)
    assert updated_party.game_deck_id == deck.id
    {:ok, _} = Parties.start_game(updated_party, scope.user.id, "jeopardy")
    assert {:error, :round_in_progress} = Games.select_deck(updated_party, scope.user.id, deck.id)
  end

  test "malformed, incomplete, or refused responses never leave a partial deck", %{
    scope: scope,
    party: party
  } do
    invalid = Map.put(generated_deck_payload(), "categories", [])
    Req.Test.stub(DeckGenerator, fn conn -> Req.Test.json(conn, generated_response(invalid)) end)
    assert {:error, :invalid_deck} = DeckGenerator.generate(scope, party.code)
    assert Games.list_decks(scope) == []

    Req.Test.stub(DeckGenerator, fn conn ->
      Req.Test.json(conn, %{"status" => "incomplete", "output" => []})
    end)

    assert {:error, :incomplete_response} = DeckGenerator.generate(scope, party.code)
    assert Games.list_decks(scope) == []

    Req.Test.stub(DeckGenerator, fn conn ->
      Req.Test.json(conn, %{
        "status" => "completed",
        "output" => [
          %{
            "type" => "message",
            "content" => [%{"type" => "refusal", "refusal" => "Cannot generate"}]
          }
        ]
      })
    end)

    assert {:error, :invalid_deck} = DeckGenerator.generate(scope, party.code)
    assert Games.list_decks(scope) == []
    assert [_] = Parties.list_category_proposals(party)
  end

  test "consumes only selected topics, including duplicate proposals, and leaves the rest for another deck",
       %{scope: scope, party: party, player: player, proposal: proposal} do
    {:ok, duplicate} =
      Parties.propose_category(Scope.for_user(player), party, %{"category" => " space "})

    others =
      for name <- ~w(Animals Geography Science Music Cinema History) do
        {:ok, topic} =
          Parties.propose_category(Scope.for_user(player), party, %{"category" => name})

        topic
      end

    selected = [proposal.id | Enum.map(Enum.take(others, 5), & &1.id)]
    last = List.last(others)

    Req.Test.stub(DeckGenerator, fn conn ->
      Req.Test.json(conn, generated_response(generated_deck_payload(selected)))
    end)

    assert {:ok, deck} = DeckGenerator.generate(scope, party.code)
    assert [%{id: id}] = Parties.list_category_proposals(party)
    assert id == last.id

    assert Jeoparty.Repo.get!(Jeoparty.Parties.CategoryProposal, duplicate.id).consumed_deck_id ==
             deck.id

    assert {:error, %Ecto.Changeset{}} =
             Parties.propose_category(Scope.for_user(player), party, %{"category" => "SPACE"})

    Req.Test.stub(DeckGenerator, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      input = body |> Jason.decode!() |> Map.fetch!("input") |> Jason.decode!()
      assert input["proposed_categories"] == [%{"proposal_id" => last.id, "topic" => "History"}]
      assert "Space" in input["previously_used_categories"]
      Req.Test.json(conn, generated_response(generated_deck_payload([last.id])))
    end)

    assert {:ok, _deck} = DeckGenerator.generate(scope, party.code)
    assert Parties.list_category_proposals(party) == []
    assert {:error, :no_proposals} = DeckGenerator.generate(scope, party.code)
  end

  test "rolls back the generated deck when another request consumes the same topic first", %{
    scope: scope,
    party: party,
    proposal: proposal
  } do
    Req.Test.stub(DeckGenerator, fn conn ->
      proposal
      |> Ecto.Changeset.change(consumed_at: DateTime.utc_now(:second))
      |> Jeoparty.Repo.update!()

      Req.Test.json(conn, generated_response(generated_deck_payload([proposal.id])))
    end)

    assert {:error, :proposals_changed} = DeckGenerator.generate(scope, party.code)
    assert Games.list_decks(scope) == []
  end

  test "only the host may generate from the party's proposals", %{
    scope: scope,
    party: party,
    player: player
  } do
    Req.Test.stub(DeckGenerator, fn _ -> flunk("Unauthorized generation must not call OpenAI") end)

    assert {:error, :not_host} = DeckGenerator.generate(Scope.for_user(player), party.code)
    assert Games.list_decks(scope) == []
  end
end
