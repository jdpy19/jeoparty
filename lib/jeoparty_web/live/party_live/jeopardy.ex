defmodule JeopartyWeb.PartyLive.Jeopardy do
  @moduledoc "State derivation shared by the party game coordinator and Jeopardy UI."

  alias Jeoparty.{Games, Parties}

  @empty_session %{
    deck: %{name: "Jeopardy", categories: []},
    phase: "board",
    current_question: nil,
    current_question_id: nil,
    clue_picker_member_id: nil,
    daily_double_member_id: nil,
    daily_double_wager: nil
  }

  def session(%{game_mode: "jeopardy"} = party) do
    case Games.ensure_session(party) do
      {:ok, session} -> session
      _ -> @empty_session
    end
  end

  def session(_party), do: @empty_session

  def attempts(%{game_mode: "jeopardy"}, %{current_question_id: question_id} = session)
      when not is_nil(question_id),
      do: Games.current_attempts(session)

  def attempts(_party, _session), do: []

  def late_attempts(_attempts, nil), do: []

  def late_attempts(attempts, first_attempt) do
    Enum.filter(attempts, fn attempt ->
      attempt.result == "pending" and attempt.buzz_round == first_attempt.buzz_round and
        attempt.id != first_attempt.id
    end)
  end

  def scores(%{game_mode: "jeopardy"}, session), do: Games.session_scores(session)
  def scores(_party, _session), do: []

  def winners([]), do: []

  def winners(scores) do
    max_score = scores |> Enum.map(& &1.score) |> Enum.max()
    Enum.filter(scores, &(&1.score == max_score))
  end

  def final_responses(%{game_mode: "jeopardy"}, session),
    do: Games.final_responses(session)

  def final_responses(_party, _session), do: []

  def categories(session), do: Enum.sort_by(session.deck.categories, & &1.position)

  def questions(category), do: Enum.sort_by(category.questions, & &1.point_value)

  def question_at(category, position),
    do: Enum.find(category.questions, &(&1.position == position))

  def current_category(%{current_question_id: nil}), do: nil

  def current_category(session) do
    Enum.find_value(session.deck.categories, fn category ->
      if Enum.any?(category.questions, &(&1.id == session.current_question_id)), do: category.name
    end)
  end

  def daily_double?(%{current_question_id: nil}), do: false
  def daily_double?(session), do: Games.daily_double?(session, session.current_question_id)

  def daily_double_ids(session), do: Games.daily_double_question_ids(session)

  def daily_double_started?(
        %{assigns: %{jeopardy_session: previous_session}},
        %{phase: "daily_double", current_question_id: question_id}
      )
      when not is_nil(question_id) do
    previous_session.phase != "daily_double" ||
      previous_session.current_question_id != question_id
  end

  def daily_double_started?(_socket, _session), do: false

  def max_wager(session, %{id: member_id}), do: Games.daily_double_max_wager(session, member_id)
  def max_wager(_session, _member), do: 0

  def completed?(question_id, completed_ids), do: question_id in completed_ids

  def buzz(party, user_id), do: Games.buzz(party, user_id)

  def select_question(party, user_id, question_id) do
    with {question_id, ""} <- Integer.parse(question_id),
         {:ok, party} <- activate(party, user_id) do
      Games.select_question(party, user_id, question_id)
    end
  end

  def assign_daily_double(party, user_id, member_id) do
    with {member_id, ""} <- Integer.parse(member_id) do
      Games.assign_daily_double(party, user_id, member_id)
    end
  end

  def submit_wager(party, user_id, wager) do
    with {wager, ""} <- Integer.parse(wager) do
      Games.submit_daily_double_wager(party, user_id, wager)
    end
  end

  def reveal_answer(party, user_id), do: Games.reveal_answer(party, user_id)
  def skip_question(party, user_id), do: Games.skip_question(party, user_id)
  def begin_final(party, user_id), do: Games.begin_final_jeopardy(party, user_id)

  def resolve_attempt(party, user_id, attempt_id, result) do
    with {attempt_id, ""} <- Integer.parse(attempt_id) do
      Games.resolve_attempt(party, user_id, attempt_id, result)
    end
  end

  def resolve_final_response(party, user_id, response_id, result) do
    with {response_id, ""} <- Integer.parse(response_id) do
      Games.resolve_final_response(party, user_id, response_id, result)
    end
  end

  defp activate(party, user_id) do
    party = Parties.get_party_by_code(party.code)

    cond do
      party.game_mode != "jeopardy" -> {:error, :not_available}
      party.game_started -> {:ok, party}
      party.game_armed -> Parties.go_game(party, user_id)
      true -> {:error, :not_ready}
    end
  end
end
