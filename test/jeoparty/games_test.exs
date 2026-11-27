defmodule Jeoparty.GamesTest do
  use Jeoparty.DataCase, async: true

  import Jeoparty.AccountsFixtures

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games
  alias Jeoparty.Games.{Category, Question, ScoreEvent}
  alias Jeoparty.Parties
  alias Jeoparty.Repo

  test "final results require all players to submit and all answers to be judged" do
    members = [%{id: 1}, %{id: 2}]
    first = %{member_id: 1, result: "correct"}
    second = %{member_id: 2, result: "incorrect"}

    refute Games.final_responses_ready?(members, [first])
    refute Games.final_responses_ready?(members, [first, %{second | result: "pending"}])
    assert Games.final_responses_ready?(members, [first, second])
  end

  test "publishes a complete six by six deck" do
    user = user_fixture()

    {:ok, deck} =
      Games.create_deck(%Scope{user: user}, %{
        "name" => "Pilot deck",
        "final_prompt" => "Final clue",
        "final_response" => "Final response"
      })

    for category_position <- 1..6 do
      {:ok, category} =
        Games.add_category(deck, %{
          name: "Category #{category_position}",
          position: category_position
        })

      for {point_value, question_position} <- Enum.with_index(Question.point_values(), 1) do
        assert {:ok, _question} =
                 Games.add_question(category, %{
                   prompt: "Clue #{category_position}-#{question_position}",
                   response: "Response",
                   point_value: point_value,
                   position: question_position
                 })
      end
    end

    assert {:ok, published} = Games.publish_deck(deck)
    assert published.status == "published"

    assert [_one, _two, _three, _four, _five, _six] =
             Repo.preload(published, categories: :questions).categories
  end

  test "does not publish an incomplete deck" do
    user = user_fixture()
    {:ok, deck} = Games.create_deck(%Scope{user: user}, %{"name" => "Draft"})

    {:ok, %Category{} = category} =
      Games.add_category(deck, %{name: "Only category", position: 1})

    assert {:ok, _question} =
             Games.add_question(category, %{
               prompt: "Clue",
               response: "Response",
               point_value: 100,
               position: 1
             })

    assert {:error, :invalid_deck} = Games.publish_deck(deck)
  end

  test "saves the editor grid as a draft" do
    user = user_fixture()
    {:ok, deck} = Games.create_deck(%Scope{user: user}, %{"name" => "Draft"})

    attrs =
      Enum.reduce(
        1..6,
        %{"name" => "Saved deck", "description" => "A test board"},
        fn category_position, attrs ->
          attrs =
            Map.put(attrs, "category_#{category_position}_name", "Category #{category_position}")

          Enum.reduce(1..6, attrs, fn question_position, question_attrs ->
            question_attrs
            |> Map.put("question_#{category_position}_#{question_position}_prompt", "Clue")
            |> Map.put("question_#{category_position}_#{question_position}_response", "Response")
          end)
        end
      )

    assert {:ok, saved} = Games.save_deck_grid(deck, attrs)
    assert saved.name == "Saved deck"
    assert Enum.count(saved.categories) == 6
    assert Enum.all?(saved.categories, &(Enum.count(&1.questions) == 6))
  end

  test "records a buzz and resolves it into a score event" do
    host = user_fixture()
    player = user_fixture()
    second_player = user_fixture()
    {:ok, deck} = published_deck(host)

    {:ok, party} =
      Parties.create_party(Scope.for_user(host), %{"name" => "Jeopardy night"})

    {:ok, _member} =
      Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, second_member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Player Two")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    {:ok, party} = Parties.go_game(party, host.id)

    {:ok, session} = Games.ensure_session(party)
    daily_double_ids = Games.daily_double_question_ids(session)
    assert [_first, _second] = daily_double_ids

    assert Enum.uniq(daily_double_ids) == daily_double_ids

    question =
      session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id not in daily_double_ids))

    assert {:ok, _session} = Games.select_question(party, host.id, question.id)
    assert {:ok, attempt} = Games.buzz(party, player.id)
    assert {:ok, second_attempt} = Games.buzz(party, second_player.id)
    assert attempt.result == "pending"
    assert {:ok, _session} = Games.resolve_attempt(party, host.id, attempt.id, "incorrect")

    expected_score = -question.point_value

    assert [
             %{username: "Player Two", score: 0},
             %{username: "Player One", score: ^expected_score}
           ] = Games.session_scores(Games.ensure_session(party) |> elem(1))

    assert %{result: "dismissed"} = Repo.get!(Jeoparty.Games.QuestionAttempt, second_attempt.id)
    assert {:ok, reset_attempt} = Games.buzz(party, second_player.id)
    assert reset_attempt.buzz_round == 2

    assert {:ok, resolved_session} =
             Games.resolve_attempt(party, host.id, reset_attempt.id, "correct")

    assert resolved_session.clue_picker_member_id == second_member.id
    assert resolved_session.phase == "answer_revealed"
    assert resolved_session.current_question_id == question.id

    assert {:ok, advanced_session} = Games.skip_question(party, host.id)
    assert advanced_session.phase == "board"
    assert is_nil(advanced_session.current_question_id)

    scores =
      party
      |> Games.ensure_session()
      |> elem(1)
      |> Games.session_scores()
      |> Map.new(&{&1.username, &1.score})

    assert scores == %{
             "Player One" => -question.point_value,
             "Player Two" => question.point_value
           }
  end

  test "a correct first buzz dismisses all late buzzes and awards points only once" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, deck} = published_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Jeopardy night"})

    {:ok, first_member} =
      Parties.join_party(Scope.for_user(first_player), party.code, "Player One")

    {:ok, second_member} =
      Parties.join_party(Scope.for_user(second_player), party.code, "Player Two")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, session} = Games.ensure_session(party)

    question =
      session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id not in Games.daily_double_question_ids(session)))

    {:ok, _} = Games.select_question(party, host.id, question.id)
    {:ok, first} = Games.buzz(party, first_player.id)
    {:ok, late} = Games.buzz(party, second_player.id)
    assert {:error, _} = Games.resolve_attempt(party, host.id, late.id, "correct")
    assert {:ok, resolved} = Games.resolve_attempt(party, host.id, first.id, "correct")
    assert resolved.phase == "answer_revealed"
    assert resolved.clue_picker_member_id == first_member.id
    assert %{result: "dismissed"} = Repo.get!(Jeoparty.Games.QuestionAttempt, late.id)
    assert {:error, _} = Games.resolve_attempt(party, host.id, late.id, "correct")
    assert {:error, _} = Games.resolve_attempt(party, host.id, first.id, "correct")
    assert {:error, _} = Games.buzz(party, second_player.id)

    assert Games.session_scores(resolved) |> Map.new(&{&1.id, &1.score}) == %{
             first_member.id => question.point_value,
             second_member.id => 0
           }

    assert Repo.aggregate(
             from(e in ScoreEvent,
               where: e.session_id == ^session.id and e.question_id == ^question.id
             ),
             :count
           ) == 1
  end

  test "assigns a Daily Double wager to one player and scores the wager" do
    host = user_fixture()
    player = user_fixture()
    other_player = user_fixture()
    {:ok, deck} = published_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Jeopardy night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, other_member} =
      Parties.join_party(Scope.for_user(other_player), party.code, "Player Two")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, session} = Games.ensure_session(party)
    [daily_double_id, second_daily_double_id] = Games.daily_double_question_ids(session)
    assert session.clue_picker_member_id in [member.id, other_member.id]

    {picker, picker_user, non_picker_user} =
      if session.clue_picker_member_id == member.id do
        {member, player, other_player}
      else
        {other_member, other_player, player}
      end

    assert Games.daily_double_max_wager(session, picker.id) == 0

    Repo.insert!(%ScoreEvent{
      session_id: session.id,
      member_id: picker.id,
      amount: -100,
      reason: "test"
    })

    assert Games.daily_double_max_wager(session, picker.id) == 0

    Repo.insert!(%ScoreEvent{
      session_id: session.id,
      member_id: picker.id,
      amount: 600,
      reason: "test"
    })

    assert {:ok, selected_session} = Games.select_question(party, host.id, daily_double_id)
    assert selected_session.phase == "daily_double"
    assert selected_session.daily_double_member_id == picker.id
    assert Games.daily_double_max_wager(selected_session, picker.id) == 500
    assert {:error, :not_available} = Games.buzz(party, non_picker_user.id)

    assert {:error, :invalid_wager} =
             Games.submit_daily_double_wager(party, picker_user.id, 501)

    assert {:ok, wagered_session} = Games.submit_daily_double_wager(party, picker_user.id, 450)
    assert wagered_session.phase == "clue"
    assert wagered_session.daily_double_wager == 450
    assert {:error, :not_available} = Games.buzz(party, non_picker_user.id)

    [attempt] = Games.current_attempts(wagered_session)
    assert attempt.member_id == picker.id
    assert {:ok, _session} = Games.resolve_attempt(party, host.id, attempt.id, "correct")
    assert {:error, _} = Games.resolve_attempt(party, host.id, attempt.id, "correct")

    scores =
      party
      |> Games.ensure_session()
      |> elem(1)
      |> Games.session_scores()
      |> Map.new(&{&1.id, &1.score})

    assert scores[picker.id] == 950
    assert scores[if(picker.id == member.id, do: other_member.id, else: member.id)] == 0

    assert {:ok, _} = Games.skip_question(party, host.id)
    assert {:ok, _} = Games.select_question(party, host.id, second_daily_double_id)
    assert Games.daily_double_max_wager(session, picker.id) == 950
    assert {:ok, wagered_session} = Games.submit_daily_double_wager(party, picker_user.id, 200)
    [attempt] = Games.current_attempts(wagered_session)
    assert {:ok, _} = Games.resolve_attempt(party, host.id, attempt.id, "incorrect")

    scores =
      party
      |> Games.ensure_session()
      |> elem(1)
      |> Games.session_scores()
      |> Map.new(&{&1.id, &1.score})

    assert scores[picker.id] == 750
    assert scores[if(picker.id == member.id, do: other_member.id, else: member.id)] == 0
  end

  test "final wagers add or subtract once from each player's accumulated score" do
    host = user_fixture()
    first = user_fixture()
    second = user_fixture()
    {:ok, deck} = published_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Jeopardy night"})
    {:ok, first_member} = Parties.join_party(Scope.for_user(first), party.code, "Player One")
    {:ok, second_member} = Parties.join_party(Scope.for_user(second), party.code, "Player Two")
    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, session} = Games.ensure_session(party)

    for member <- [first_member, second_member] do
      Repo.insert!(%ScoreEvent{
        session_id: session.id,
        member_id: member.id,
        amount: 500,
        reason: "test"
      })
    end

    session |> Ecto.Changeset.change(phase: "final_jeopardy") |> Repo.update!()

    assert {:ok, first_response} =
             Games.submit_final_response(party, first.id, %{
               "wager" => "200",
               "answer" => "Answer"
             })

    assert {:ok, second_response} =
             Games.submit_final_response(party, second.id, %{
               "wager" => "300",
               "answer" => "Answer"
             })

    assert {:ok, _} = Games.resolve_final_response(party, host.id, first_response.id, "correct")

    assert {:ok, _} =
             Games.resolve_final_response(party, host.id, second_response.id, "incorrect")

    assert {:error, _} =
             Games.resolve_final_response(party, host.id, first_response.id, "correct")

    scores = session |> Games.session_scores() |> Map.new(&{&1.id, &1.score})
    assert scores == %{first_member.id => 700, second_member.id => 200}
  end

  test "rejects buzzes after the host reveals the answer" do
    host = user_fixture()
    player = user_fixture()
    {:ok, deck} = published_deck(host)

    {:ok, party} =
      Parties.create_party(Scope.for_user(host), %{"name" => "Jeopardy night"})

    {:ok, _member} =
      Parties.join_party(Scope.for_user(player), party.code, "Player One")

    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    {:ok, party} = Parties.go_game(party, host.id)

    {:ok, session} = Games.ensure_session(party)
    daily_double_ids = Games.daily_double_question_ids(session)

    question =
      session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id not in daily_double_ids))

    assert {:ok, _session} = Games.select_question(party, host.id, question.id)
    assert {:ok, revealed_session} = Games.reveal_answer(party, host.id)
    assert revealed_session.phase == "answer_revealed"
    assert {:error, :not_available} = Games.buzz(party, player.id)
  end

  test "starting a new Jeopardy game resets the deck session" do
    host = user_fixture()
    player = user_fixture()
    {:ok, deck} = published_deck(host)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Jeopardy night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Games.select_deck(party, host.id, deck.id)
    {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, first_session} = Games.ensure_session(party)

    question =
      first_session.deck.categories
      |> Enum.flat_map(& &1.questions)
      |> Enum.find(&(&1.id not in Games.daily_double_question_ids(first_session)))

    assert {:ok, _session} = Games.select_question(party, host.id, question.id)
    assert {:ok, attempt} = Games.buzz(party, player.id)
    assert {:ok, _session} = Games.resolve_attempt(party, host.id, attempt.id, "correct")
    assert Games.completed_question_ids(first_session) == [question.id]
    assert Games.session_scores(first_session) != []

    assert {:ok, party} = Parties.end_round(party, host.id)
    assert {:ok, party} = Parties.start_game(party, host.id, "jeopardy")
    assert {:ok, party} = Parties.go_game(party, host.id)
    assert {:ok, second_session} = Games.ensure_session(party)

    refute second_session.id == first_session.id
    assert second_session.round_number == party.round_number
    assert second_session.phase == "board"
    assert second_session.current_question_id == nil
    assert Games.completed_question_ids(second_session) == []
    assert Enum.map(Games.session_scores(second_session), & &1.score) == [0]
    assert Games.final_responses(second_session) == []

    assert [_first_daily_double, _second_daily_double] =
             Games.daily_double_question_ids(second_session)
  end

  defp published_deck(host) do
    {:ok, deck} =
      Games.create_deck(Scope.for_user(host), %{
        "name" => "Pilot deck",
        "final_prompt" => "Final clue",
        "final_response" => "Final response"
      })

    for category_position <- 1..6 do
      {:ok, category} =
        Games.add_category(deck, %{
          name: "Category #{category_position}",
          position: category_position
        })

      for {point_value, question_position} <- Enum.with_index(Question.point_values(), 1) do
        {:ok, _question} =
          Games.add_question(category, %{
            prompt: "Clue",
            response: "Response",
            point_value: point_value,
            position: question_position
          })
      end
    end

    Games.publish_deck(deck)
  end
end
