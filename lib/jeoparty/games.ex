defmodule Jeoparty.Games do
  @moduledoc "Deck authoring and Jeopardy game-domain operations."

  import Ecto.Query

  alias Jeoparty.Accounts.Scope

  alias Jeoparty.Games.{
    Category,
    Deck,
    FinalResponse,
    Question,
    QuestionAttempt,
    QuestionState,
    ScoreEvent,
    Session
  }

  alias Jeoparty.Parties.Member
  alias Jeoparty.Parties.Party
  alias Jeoparty.Repo

  @category_count 6
  @questions_per_category 6

  def list_decks(%Scope{user: user}) do
    Deck
    |> where([d], d.host_id == ^user.id)
    |> order_by([d], desc: d.updated_at)
    |> Repo.all()
  end

  def list_published_decks(%Scope{user: user}) do
    Deck
    |> where([d], d.host_id == ^user.id and d.status == "published")
    |> order_by([d], asc: d.name)
    |> Repo.all()
  end

  def select_deck(%Party{} = party, host_user_id, deck_id) do
    with true <- party.host_id == host_user_id,
         %Deck{} = deck <- published_deck_for_host(deck_id, host_user_id),
         {:ok, updated_party} <- select_lobby_deck(party, deck) do
      Jeoparty.Parties.broadcast(updated_party, :changed)
      {:ok, Repo.preload(updated_party, :game_deck)}
    else
      false -> {:error, :not_host}
      nil -> {:error, :deck_not_found}
      error -> error
    end
  end

  defp select_lobby_deck(party, deck) do
    query =
      from(p in Party,
        where:
          p.id == ^party.id and p.host_id == ^party.host_id and is_nil(p.closed_at) and
            not p.game_started and not p.game_armed,
        update: [set: [game_deck_id: ^deck.id, updated_at: ^DateTime.utc_now(:second)]],
        select: p
      )

    case Repo.update_all(query, []) do
      {1, [updated_party]} -> {:ok, updated_party}
      _ -> {:error, :round_in_progress}
    end
  end

  def current_session(%Party{game_deck_id: nil}), do: nil

  def current_session(%Party{} = party) do
    from(s in Session,
      where:
        s.party_id == ^party.id and s.deck_id == ^party.game_deck_id and
          s.round_number == ^party.round_number
    )
    |> Repo.one()
    |> case do
      nil -> nil
      session -> preload_session(session)
    end
  end

  def ensure_session(%Party{game_deck_id: nil}), do: {:error, :deck_required}

  def ensure_session(%Party{} = party) do
    Repo.transaction(fn ->
      lock_party(party.id)

      case Repo.get_by(Session, party_id: party.id) do
        %Session{deck_id: deck_id, round_number: round_number} = session
        when deck_id == party.game_deck_id and round_number == party.round_number ->
          session

        %Session{} = session ->
          {:ok, _deleted_session} = Repo.delete(session)
          insert_session!(party)

        nil ->
          insert_session!(party)
      end
    end)
    |> case do
      {:ok, session} -> {:ok, preload_session(session)}
      error -> error
    end
  end

  defp insert_session!(party) do
    clue_picker_member_id =
      Repo.one(
        from(m in Member,
          where: m.party_id == ^party.id and is_nil(m.left_at),
          order_by: fragment("RANDOM()"),
          select: m.id,
          limit: 1
        )
      )

    %Session{
      party_id: party.id,
      deck_id: party.game_deck_id,
      round_number: party.round_number,
      clue_picker_member_id: clue_picker_member_id
    }
    |> Session.changeset(%{})
    |> Repo.insert!()
  end

  # credo:disable-for-next-line Credo.Check.Refactor.Nesting
  def select_question(%Party{} = party, host_user_id, question_id) do
    with true <- party.host_id == host_user_id,
         {:ok, session} <- ensure_session(party),
         true <- session.phase == "board",
         false <- question_completed?(session.id, question_id),
         %Question{} = question <- question_for_deck(question_id, party.game_deck_id) do
      now = DateTime.utc_now()

      Repo.transaction(fn ->
        %QuestionState{session_id: session.id, question_id: question.id}
        |> QuestionState.changeset(%{
          "status" => "active",
          "selected_at" => now,
          "session_id" => session.id,
          "question_id" => question.id
        })
        |> Repo.insert!(
          on_conflict: [set: [status: "active", selected_at: now]],
          conflict_target: [:session_id, :question_id]
        )

        session
        |> Ecto.Changeset.change(
          status: "active",
          phase: question_phase(session, question),
          current_question_id: question.id,
          daily_double_member_id: daily_double_member_id(session, question),
          daily_double_wager: nil
        )
        |> Repo.update!()
      end)
      # credo:disable-for-next-line Credo.Check.Refactor.Nesting
      |> case do
        {:ok, updated_session} -> {:ok, preload_session(updated_session)}
        error -> error
      end
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_host}
      nil -> {:error, :question_not_found}
      error -> error
    end
  end

  def completed_question_ids(%Session{id: session_id}) do
    from(s in QuestionState,
      where: s.session_id == ^session_id and s.status == "complete",
      select: s.question_id
    )
    |> Repo.all()
  end

  def completed_question_ids(_session), do: []

  def board_complete?(%Session{id: session_id}) do
    Repo.aggregate(
      from(s in QuestionState, where: s.session_id == ^session_id and s.status == "complete"),
      :count
    ) == 36
  end

  def board_complete?(_session), do: false

  def daily_double_question_ids(%Session{id: session_id, deck: %Deck{categories: categories}}) do
    categories
    |> Enum.flat_map(& &1.questions)
    |> Enum.sort_by(fn question ->
      :crypto.hash(:sha256, "jeoparty-daily-double:#{session_id}:#{question.id}")
    end)
    |> Enum.take(2)
    |> Enum.map(& &1.id)
  end

  def daily_double_question_ids(_session), do: []

  def daily_double?(session, question_id),
    do: question_id in daily_double_question_ids(session)

  def daily_double_max_wager(%Session{} = session, member_id) do
    max(session_score(session.id, member_id), 0)
  end

  def assign_daily_double(%Party{} = party, host_user_id, member_id) do
    with true <- party.host_id == host_user_id,
         {:ok, session} <- ensure_session(party),
         true <- session.phase == "daily_double",
         %Member{} = member <- active_member_by_id(party.id, member_id),
         true <- is_nil(session.daily_double_member_id) do
      session
      |> Session.changeset(%{daily_double_member_id: member.id})
      |> Repo.update()
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_available}
      nil -> {:error, :not_available}
      error -> error
    end
  end

  # credo:disable-for-next-line Credo.Check.Refactor.Nesting
  def submit_daily_double_wager(%Party{} = party, user_id, wager) when is_integer(wager) do
    with true <- party.game_mode == "jeopardy" and party.game_started,
         %Member{} = member <- active_member(party.id, user_id),
         {:ok, session} <- ensure_session(party),
         true <- session.phase == "daily_double",
         true <- session.daily_double_member_id == member.id,
         %Question{} = question <- session.current_question do
      if wager >= 0 and wager <= daily_double_max_wager(session, member.id) do
        persist_daily_double_wager(party, session, question, member, wager)
      else
        {:error, :invalid_wager}
      end
    else
      false -> {:error, :not_available}
      nil -> {:error, :not_available}
      _ -> {:error, :invalid_wager}
    end
  end

  def submit_daily_double_wager(_party, _user_id, _wager), do: {:error, :invalid_wager}

  defp persist_daily_double_wager(party, session, question, member, wager) do
    Repo.transaction(fn ->
      create_daily_double_attempt!(session, question, member)

      session
      |> Session.changeset(%{phase: "clue", daily_double_wager: wager})
      |> Repo.update!()
    end)
    # credo:disable-for-next-line Credo.Check.Refactor.Nesting
    |> case do
      {:ok, updated_session} -> {:ok, preload_session(updated_session)}
      error -> error
    end
    |> broadcast_game_change(party)
  end

  defp create_daily_double_attempt!(session, question, member) do
    attempt_number =
      QuestionAttempt
      |> where([a], a.session_id == ^session.id and a.question_id == ^question.id)
      |> Repo.aggregate(:count)

    %QuestionAttempt{
      session_id: session.id,
      question_id: question.id,
      member_id: member.id,
      buzz_round: 1
    }
    |> QuestionAttempt.changeset(%{
      "clicked_at" => DateTime.utc_now(),
      "attempt_number" => attempt_number + 1
    })
    |> Repo.insert!()
  end

  def skip_question(%Party{} = party, host_user_id) do
    with true <- party.host_id == host_user_id,
         {:ok, session} <- ensure_session(party),
         true <- session.phase in ["daily_double", "clue", "answer_revealed"],
         %Question{} = question <- session.current_question do
      now = DateTime.utc_now()

      Repo.transaction(fn ->
        complete_question(session, question, now)
      end)
      |> case do
        {:ok, updated_session} -> {:ok, preload_session(updated_session)}
        error -> error
      end
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_host}
      nil -> {:error, :not_available}
      error -> error
    end
  end

  def reveal_answer(%Party{} = party, host_user_id) do
    with true <- party.host_id == host_user_id,
         {:ok, session} <- ensure_session(party),
         true <- session.phase == "clue",
         %Question{} <- session.current_question do
      session
      |> Session.changeset(%{phase: "answer_revealed"})
      |> Repo.update()
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_host}
      nil -> {:error, :not_available}
      error -> error
    end
  end

  def buzz(%Party{} = party, user_id) do
    with_game_lock(party, &record_buzz(&1, user_id))
  end

  defp record_buzz(party, user_id) do
    with true <- party.game_mode == "jeopardy" and party.game_started,
         %Member{} = member <- active_member(party.id, user_id),
         {:ok, session} <- ensure_session(party),
         %Question{} = question <- session.current_question,
         true <- session.phase == "clue",
         false <- daily_double?(session, question.id) do
      buzz_round = current_buzz_round(session.id, question.id)

      if attempt_exists?(session.id, question.id, member.id, buzz_round) do
        {:error, :already_attempted}
      else
        attempt_number =
          QuestionAttempt
          |> where([a], a.session_id == ^session.id and a.question_id == ^question.id)
          |> Repo.aggregate(:count)

        %QuestionAttempt{
          session_id: session.id,
          question_id: question.id,
          member_id: member.id,
          buzz_round: buzz_round
        }
        |> QuestionAttempt.changeset(%{
          "clicked_at" => DateTime.utc_now(),
          "attempt_number" => attempt_number + 1
        })
        |> Repo.insert()
      end
    else
      false -> {:error, :not_available}
      true -> {:error, :not_available}
      nil -> {:error, :not_available}
      _ -> {:error, :already_attempted}
    end
  end

  def begin_final_jeopardy(%Party{} = party, host_user_id) do
    with true <- party.host_id == host_user_id,
         true <- party.game_started && party.game_mode == "jeopardy",
         {:ok, %{phase: "board"} = session} <- ensure_session(party) do
      session
      |> Ecto.Changeset.change(
        status: "active",
        phase: "final_jeopardy",
        current_question_id: nil
      )
      |> Repo.update()
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_available}
      {:ok, _session} -> {:error, :not_available}
      error -> error
    end
  end

  def final_responses(%Session{id: session_id}) do
    from(r in FinalResponse,
      join: m in assoc(r, :member),
      join: u in assoc(m, :user),
      where: r.session_id == ^session_id,
      order_by: [asc: r.inserted_at, asc: r.id],
      select: %{
        id: r.id,
        member_id: m.id,
        username: m.username,
        signature: u.signature,
        wager: r.wager,
        answer: r.answer,
        result: r.result
      }
    )
    |> Repo.all()
  end

  def reveal_final_results(%Party{} = party, host_user_id) do
    party = Repo.get!(Party, party.id)

    with true <-
           party.host_id == host_user_id and party.game_started and party.game_mode == "jeopardy",
         {:ok, %{phase: "final_jeopardy"} = session} <- ensure_session(party),
         true <- final_results_ready?(party, session) do
      session
      |> Session.changeset(%{phase: "final_results"})
      |> Repo.update()
      |> broadcast_game_change(party)
    else
      _ -> {:error, :not_available}
    end
  end

  def final_results_ready?(party, session) do
    final_responses_ready?(Jeoparty.Parties.list_members(party), final_responses(session))
  end

  def reveal_final_winner(%Party{} = party, host_user_id) do
    party = Repo.get!(Party, party.id)

    with true <-
           party.host_id == host_user_id and party.game_started and party.game_mode == "jeopardy",
         {:ok, %{phase: "final_results"} = session} <- ensure_session(party) do
      session
      |> Session.changeset(%{phase: "final_winner"})
      |> Repo.update()
      |> broadcast_game_change(party)
    else
      _ -> {:error, :not_available}
    end
  end

  def final_responses_ready?(members, responses) do
    judged_members =
      Enum.reduce_while(responses, MapSet.new(), fn response, judged ->
        case response.result do
          "pending" ->
            {:halt, :pending}

          result when result in ["correct", "incorrect"] ->
            {:cont, MapSet.put(judged, response.member_id)}

          _ ->
            {:cont, judged}
        end
      end)

    members != [] and judged_members != :pending and
      Enum.all?(members, &MapSet.member?(judged_members, &1.id))
  end

  def submit_final_response(%Party{} = party, user_id, attrs) do
    party = Repo.get!(Party, party.id)

    with true <- party.game_mode == "jeopardy" && party.game_started,
         %Member{} = member <- active_member(party.id, user_id),
         {:ok, session} <- ensure_session(party),
         true <- session.phase == "final_jeopardy",
         {wager, ""} <- Integer.parse(Map.get(attrs, "wager", "")),
         true <- wager >= 0 and wager <= max(session_score(session.id, member.id), 0),
         answer when is_binary(answer) <- Map.get(attrs, "answer", ""),
         true <- String.trim(answer) != "" and String.length(answer) <= 500 do
      %FinalResponse{session_id: session.id, member_id: member.id}
      |> FinalResponse.changeset(%{
        "wager" => wager,
        "answer" => String.trim(answer)
      })
      |> Repo.insert()
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_available}
      nil -> {:error, :not_available}
      _ -> {:error, :invalid_response}
    end
  end

  def resolve_final_response(%Party{} = party, host_user_id, response_id, result)
      when result in ~w(correct incorrect) do
    with true <- party.host_id == host_user_id,
         {:ok, session} <- ensure_session(party),
         true <- session.phase == "final_jeopardy",
         %FinalResponse{} = response <- Repo.get(FinalResponse, response_id),
         true <- response.session_id == session.id and response.result == "pending" do
      amount = if result == "correct", do: response.wager, else: -response.wager

      Repo.transaction(fn ->
        response
        |> FinalResponse.changeset(%{"result" => result})
        |> Repo.update!()

        %ScoreEvent{session_id: session.id, member_id: response.member_id}
        |> ScoreEvent.changeset(%{"amount" => amount, "reason" => "final_jeopardy_#{result}"})
        |> Repo.insert!()
      end)
      |> broadcast_game_change(party)
    else
      false -> {:error, :not_authorized}
      nil -> {:error, :not_available}
      _ -> {:error, :invalid_response}
    end
  end

  def current_attempts(%Session{id: session_id, current_question_id: question_id}) do
    from(a in QuestionAttempt,
      join: m in assoc(a, :member),
      where: a.session_id == ^session_id and a.question_id == ^question_id,
      order_by: [asc: a.clicked_at, asc: a.id],
      select: %{
        id: a.id,
        member_id: m.id,
        username: m.username,
        clicked_at: a.clicked_at,
        answer: a.answer,
        buzz_round: a.buzz_round,
        result: a.result
      }
    )
    |> Repo.all()
  end

  def session_scores(%Session{id: session_id, party_id: party_id}) do
    from(m in Member,
      join: u in assoc(m, :user),
      left_join: e in ScoreEvent,
      on: e.member_id == m.id and e.session_id == ^session_id,
      where: m.party_id == ^party_id and is_nil(m.left_at),
      group_by: [m.id, m.username, u.avatar, u.signature],
      order_by: [desc: coalesce(sum(e.amount), 0), asc: m.username],
      select: %{
        id: m.id,
        username: m.username,
        avatar: u.avatar,
        signature: u.signature,
        score: coalesce(sum(e.amount), 0),
        rank:
          fragment(
            "row_number() over (order by coalesce(sum(?), 0) desc, ? asc)",
            e.amount,
            m.username
          )
      }
    )
    |> Repo.all()
  end

  def resolve_attempt(%Party{} = party, host_user_id, attempt_id, result)
      when result in ~w(correct incorrect) do
    with_game_lock(party, &resolve_pending_attempt(&1, host_user_id, attempt_id, result))
  end

  defp resolve_pending_attempt(party, host_user_id, attempt_id, result) do
    with true <- party.host_id == host_user_id,
         true <- party.game_mode == "jeopardy" and party.game_started,
         {:ok, session} <- ensure_session(party),
         %QuestionAttempt{} = attempt <- Repo.get(QuestionAttempt, attempt_id),
         true <- attempt.session_id == session.id and attempt.result == "pending",
         true <- first_pending_attempt?(attempt),
         %Question{} = question <- Repo.get(Question, attempt.question_id),
         true <- question.id == session.current_question_id,
         true <- session.phase in ["clue", "answer_revealed"],
         true <- not question_completed?(session.id, question.id) do
      resolve_attempt_transaction(attempt, session, question, result)
    else
      false -> {:error, :not_authorized}
      nil -> {:error, :not_available}
      _ -> {:error, :invalid_attempt}
    end
  end

  defp resolve_attempt_transaction(attempt, session, question, result) do
    now = DateTime.utc_now()
    daily_double? = daily_double?(session, question.id)

    value =
      if daily_double?,
        do: session.daily_double_wager || question.point_value * 2,
        else: question.point_value

    amount = attempt_score(result, value, attempt.buzz_round)

    Repo.transaction(fn ->
      attempt
      |> QuestionAttempt.changeset(%{"result" => result, "resolved_at" => now})
      |> Repo.update!()

      dismiss_pending_attempts(attempt, now)

      %ScoreEvent{
        session_id: session.id,
        member_id: attempt.member_id,
        question_id: question.id
      }
      |> ScoreEvent.changeset(%{
        "amount" => amount,
        "reason" => "jeopardy_#{result}",
        "metadata" => %{
          "daily_double" => daily_double?,
          "point_value" => question.point_value,
          "wager" => if(daily_double?, do: value, else: nil),
          "payout_multiplier" => 1,
          "penalty_applied" => result == "incorrect" and attempt.buzz_round == 1
        }
      })
      |> Repo.insert!()

      complete_question_if_correct(result, session, question, attempt.member_id, now)
    end)
  end

  defp attempt_score("correct", value, _buzz_round), do: value
  defp attempt_score("incorrect", value, 1), do: -value
  defp attempt_score("incorrect", _value, _later_buzz_round), do: 0

  defp complete_question_if_correct("correct", session, question, member_id, now) do
    mark_question_complete!(session, question, now)

    session
    |> Ecto.Changeset.change(
      phase: "answer_revealed",
      clue_picker_member_id: member_id
    )
    |> Repo.update!()
  end

  defp complete_question_if_correct(_result, session, _question, _member_id, _now), do: session

  defp complete_question(session, question, now, attrs \\ []) do
    mark_question_complete!(session, question, now)

    session
    |> Ecto.Changeset.change(Keyword.merge([phase: "board", current_question_id: nil], attrs))
    |> Repo.update!()
  end

  defp mark_question_complete!(session, question, now) do
    Repo.get_by!(QuestionState, session_id: session.id, question_id: question.id)
    |> QuestionState.changeset(%{"status" => "complete", "completed_at" => now})
    |> Repo.update!()
  end

  defp active_member(party_id, user_id) do
    from(m in Member,
      where: m.party_id == ^party_id and m.user_id == ^user_id and is_nil(m.left_at)
    )
    |> Repo.one()
  end

  defp active_member_by_id(party_id, member_id) do
    from(m in Member,
      where: m.party_id == ^party_id and m.id == ^member_id and is_nil(m.left_at)
    )
    |> Repo.one()
  end

  defp attempt_exists?(session_id, question_id, member_id, buzz_round),
    do:
      Repo.exists?(
        from(a in QuestionAttempt,
          where:
            a.session_id == ^session_id and a.question_id == ^question_id and
              a.member_id == ^member_id and a.buzz_round == ^buzz_round
        )
      )

  defp current_buzz_round(session_id, question_id) do
    latest_round =
      Repo.one(
        from(a in QuestionAttempt,
          where: a.session_id == ^session_id and a.question_id == ^question_id,
          select: max(a.buzz_round)
        )
      )

    if is_nil(latest_round) do
      1
    else
      pending_in_latest_round? =
        Repo.exists?(
          from(a in QuestionAttempt,
            where:
              a.session_id == ^session_id and a.question_id == ^question_id and
                a.buzz_round == ^latest_round and a.result == "pending"
          )
        )

      if pending_in_latest_round?, do: latest_round, else: latest_round + 1
    end
  end

  defp dismiss_pending_attempts(attempt, now) do
    Repo.update_all(
      from(a in QuestionAttempt,
        where:
          a.session_id == ^attempt.session_id and a.question_id == ^attempt.question_id and
            a.id != ^attempt.id and a.result == "pending"
      ),
      set: [result: "dismissed", resolved_at: now, updated_at: DateTime.truncate(now, :second)]
    )
  end

  defp with_game_lock(party, action) do
    Repo.transaction(fn ->
      lock_party(party.id)

      case action.(Repo.get!(Party, party.id)) do
        {:ok, result} -> result
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
    |> broadcast_game_change(party)
  end

  defp lock_party(party_id), do: Repo.query!("SELECT pg_advisory_xact_lock($1)", [party_id])

  defp first_pending_attempt?(attempt) do
    first_pending_attempt_id =
      QuestionAttempt
      |> where(
        [a],
        a.session_id == ^attempt.session_id and a.question_id == ^attempt.question_id and
          a.buzz_round == ^attempt.buzz_round and a.result == "pending"
      )
      |> order_by([a], asc: a.clicked_at, asc: a.id)
      |> select([a], a.id)
      |> limit(1)
      |> Repo.one()

    first_pending_attempt_id == attempt.id
  end

  defp broadcast_game_change({:ok, result}, party) do
    Jeoparty.Parties.broadcast(party, :changed)
    {:ok, result}
  end

  defp broadcast_game_change(error, _party), do: error

  defp question_completed?(session_id, question_id) do
    match?(
      %QuestionState{status: "complete"},
      Repo.get_by(QuestionState, session_id: session_id, question_id: question_id)
    )
  end

  defp question_phase(session, question) do
    if daily_double?(session, question.id), do: "daily_double", else: "clue"
  end

  defp daily_double_member_id(session, question) do
    if daily_double?(session, question.id), do: session.clue_picker_member_id
  end

  defp session_score(session_id, member_id) do
    Repo.one(
      from(e in ScoreEvent,
        where: e.session_id == ^session_id and e.member_id == ^member_id,
        select: coalesce(sum(e.amount), 0)
      )
    )
  end

  def create_deck(%Scope{user: user}, attrs) do
    %Deck{host_id: user.id}
    |> Deck.changeset(attrs)
    |> Repo.insert()
  end

  def create_published_deck(%Scope{} = scope, attrs) do
    Repo.transaction(fn ->
      with {:ok, deck} <-
             create_deck(
               scope,
               Map.take(attrs, ["name", "description", "final_prompt", "final_response"])
             ),
           {:ok, deck} <- save_deck_grid(deck, attrs),
           {:ok, deck} <- publish_deck(deck) do
        deck
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  rescue
    Ecto.InvalidChangesetError -> {:error, :invalid_deck}
  end

  def get_deck!(%Scope{user: user}, id), do: get_deck!(user.id, id)

  def get_deck!(host_id, id) do
    Deck
    |> where([d], d.id == ^id and d.host_id == ^host_id)
    |> preload(categories: :questions)
    |> Repo.one!()
  end

  def add_category(%Deck{id: deck_id}, attrs) do
    %Category{deck_id: deck_id}
    |> Category.changeset(attrs)
    |> Repo.insert()
  end

  def add_question(%Category{id: category_id}, attrs) do
    %Question{category_id: category_id}
    |> Question.changeset(attrs)
    |> Repo.insert()
  end

  def save_deck_grid(%Deck{} = deck, attrs) do
    Repo.transaction(fn ->
      deck =
        deck
        |> Deck.changeset(
          Map.take(attrs, ["name", "description", "final_prompt", "final_response"])
        )
        |> Repo.update!()

      save_deck_categories!(deck, attrs)

      get_deck!(deck.host_id, deck.id)
    end)
  end

  defp save_deck_categories!(deck, attrs) do
    Enum.each(1..@category_count, fn category_position ->
      category = save_category!(deck, category_position, attrs)
      save_questions!(category, attrs)
    end)
  end

  defp save_questions!(category, attrs) do
    Enum.each(1..@questions_per_category, fn question_position ->
      save_question!(category, question_position, attrs)
    end)
  end

  defp save_category!(deck, position, attrs) do
    category =
      Repo.get_by(Category, deck_id: deck.id, position: position) || %Category{deck_id: deck.id}

    category
    |> Category.changeset(%{
      "name" => Map.get(attrs, "category_#{position}_name", "Category #{position}"),
      "position" => position,
      "deck_id" => deck.id
    })
    |> Repo.insert_or_update!()
  end

  defp save_question!(category, position, attrs) do
    prompt = Map.get(attrs, "question_#{category.position}_#{position}_prompt", "")
    response = Map.get(attrs, "question_#{category.position}_#{position}_response", "")

    if String.trim(prompt) == "" and String.trim(response) == "" do
      :ok
    else
      question =
        Repo.get_by(Question, category_id: category.id, position: position) ||
          %Question{category_id: category.id}

      question
      |> Question.changeset(%{
        "prompt" => prompt,
        "response" => response,
        "point_value" => position * 100,
        "position" => position,
        "category_id" => category.id
      })
      |> Repo.insert_or_update!()
    end
  end

  def publish_deck(%Deck{} = deck) do
    deck = Repo.preload(deck, categories: :questions)

    if valid_deck?(deck) do
      deck
      |> Deck.changeset(%{status: "published"})
      |> Repo.update()
    else
      {:error, :invalid_deck}
    end
  end

  def valid_deck?(%Deck{categories: categories} = deck) do
    length(categories) == @category_count and
      valid_final_jeopardy?(deck) and
      Enum.all?(categories, &(length(&1.questions) == @questions_per_category)) and
      Enum.all?(categories, fn category ->
        Enum.map(category.questions, & &1.point_value) == Question.point_values()
      end)
  end

  defp valid_final_jeopardy?(%Deck{final_prompt: prompt, final_response: response}),
    do: String.trim(prompt || "") != "" and String.trim(response || "") != ""

  defp published_deck_for_host(deck_id, host_id) do
    Deck
    |> where([d], d.id == ^deck_id and d.host_id == ^host_id and d.status == "published")
    |> Repo.one()
  end

  defp question_for_deck(question_id, deck_id) do
    from(q in Question,
      join: c in Category,
      on: c.id == q.category_id,
      where: q.id == ^question_id and c.deck_id == ^deck_id
    )
    |> Repo.one()
  end

  defp preload_session(session),
    do: Repo.preload(session, deck: [categories: :questions], current_question: [])
end
