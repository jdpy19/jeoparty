defmodule Jeoparty.Parties do
  @moduledoc """
  Party creation, membership, and game-room interactions.

  Fast Finger uses server timestamps. Clicking during the countdown adds the
  configurable `:fast_finger_false_start_penalty_ms` penalty (1,000 ms by
  default). Equal adjusted times are ordered by the raw server timestamp and
  click id.
  """

  import Ecto.Query

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games.RecentlyKnighted

  alias Jeoparty.Parties.{
    ActivityWorker,
    BroadcastCoalescer,
    CategoryProposal,
    Click,
    Member,
    Party,
    Round,
    Scoring
  }

  alias Jeoparty.Repo

  @topic_prefix "party:"
  @game_modes ["jeopardy", "fastest_finger", "click_race", "recently_knighted"]
  @click_race_false_start_penalty 10
  @false_start_penalty_ms Application.compile_env(
                            :jeoparty,
                            :fast_finger_false_start_penalty_ms,
                            1_000
                          )

  def fast_finger_false_start_penalty_ms, do: @false_start_penalty_ms
  def click_race_false_start_penalty, do: @click_race_false_start_penalty

  def game_modes do
    if Application.get_env(:jeoparty, :dev_routes, false),
      do: @game_modes ++ ["test_mode"],
      else: @game_modes
  end

  def game_mode_label("click_race"), do: "Click race"
  def game_mode_label("jeopardy"), do: "Jeopardy"
  def game_mode_label("test_mode"), do: "Test mode"
  def game_mode_label("recently_knighted"), do: "Recently Knighted"
  def game_mode_label(_mode), do: "Fastest finger"

  def game_mode_description("click_race"), do: "Be the first player to reach the click target."

  def game_mode_description("jeopardy"), do: "Play a six-category Jeopardy board."

  def game_mode_description("test_mode"),
    do: "Try every player controller; the host sees each input."

  def game_mode_description("recently_knighted"),
    do: "Two sides battle across a tiny knight arena."

  def game_mode_description(_mode), do: "The first click wins the round."

  def list_winner_leaderboard(%Party{id: party_id}), do: list_winner_leaderboard(party_id)

  def list_winner_leaderboard(party_id) do
    from(r in Round,
      where: r.party_id == ^party_id and not is_nil(r.winner_username),
      group_by: [r.winner_username, r.winner_avatar],
      order_by: [desc: count(r.id), asc: r.winner_username],
      select: %{
        id: min(r.id),
        username: r.winner_username,
        avatar: r.winner_avatar,
        wins: count(r.id),
        score: sum(r.winner_score),
        rank:
          fragment("row_number() over (order by count(?) desc, ? asc)", r.id, r.winner_username)
      }
    )
    |> Repo.all()
  end

  def list_round_history(%Party{id: party_id}), do: list_round_history(party_id)

  def list_round_history(party_id) do
    from(r in Round,
      where: r.party_id == ^party_id,
      order_by: [desc: r.round_number]
    )
    |> Repo.all()
  end

  def topic(%Party{id: id}), do: topic(id)
  def topic(id), do: @topic_prefix <> to_string(id)

  def get_party_by_code(code) when is_binary(code) do
    from(p in Party, where: p.code == ^normalize_code(code) and is_nil(p.closed_at))
    |> Repo.one()
    |> case do
      nil -> nil
      party -> Repo.preload(party, members: :user)
    end
  end

  def get_party_by_code_including_history(code) when is_binary(code) do
    Party
    |> Repo.get_by(code: normalize_code(code))
    |> case do
      nil -> nil
      party -> Repo.preload(party, members: :user)
    end
  end

  def list_parties_for_user(user_id) do
    from(p in Party,
      left_join: m in Member,
      on: m.party_id == p.id and m.user_id == ^user_id and is_nil(m.left_at),
      where: is_nil(p.closed_at) and (p.host_id == ^user_id or not is_nil(m.id)),
      order_by: [desc: p.inserted_at],
      distinct: p.id
    )
    |> Repo.all()
  end

  def active_party_for_user(user_id) do
    from(p in Party,
      left_join: m in Member,
      on: m.party_id == p.id and m.user_id == ^user_id and is_nil(m.left_at),
      where: is_nil(p.closed_at) and (p.host_id == ^user_id or not is_nil(m.id)),
      order_by: [desc: p.inserted_at],
      limit: 1
    )
    |> Repo.one()
  end

  def list_party_history_for_user(user_id) do
    from(p in Party,
      left_join: m in Member,
      on: m.party_id == p.id and m.user_id == ^user_id,
      left_join: r in Round,
      on: r.winner_member_id == m.id,
      where:
        (p.host_id == ^user_id and not is_nil(p.closed_at)) or
          (not is_nil(m.id) and (not is_nil(m.left_at) or not is_nil(p.closed_at))),
      group_by: [p.id, m.id],
      order_by: [desc: fragment("coalesce(?, ?)", p.closed_at, m.left_at)],
      select_merge: %{
        history_role:
          fragment("CASE WHEN ? = ? THEN 'host' ELSE 'player' END", p.host_id, ^user_id),
        history_clicks: fragment("coalesce(?, 0)", m.clicks),
        history_wins: count(r.id),
        history_ended_at: fragment("coalesce(?, ?)", p.closed_at, m.left_at)
      }
    )
    |> Repo.all()
  end

  def create_party(%Scope{user: user}, attrs) do
    if active_party_for_user(user.id) do
      {:error, :already_in_party}
    else
      name = Map.get(attrs, "name", "")

      %Party{host_id: user.id}
      |> Party.changeset(%{name: name, code: generate_code()})
      |> Repo.insert()
      |> case do
        {:ok, party} ->
          {:ok, Repo.preload(party, members: :user)}

        error ->
          error
      end
    end
  end

  def join_party(%Scope{user: user}, code, username) do
    case active_party_for_user(user.id) do
      %Party{} = active_party ->
        {:error, {:already_in_party, active_party}}

      nil ->
        with %Party{} = party <- get_party_by_code(code),
             false <- host?(party, user.id),
             {:ok, member} <- join_or_reactivate_member(party, user.id, username) do
          broadcast(party, :changed)
          enqueue_activity("joined", member.id)
          {:ok, Repo.preload(member, :user)}
        else
          nil -> {:error, :not_found}
          false -> {:error, :host_cannot_join}
          error -> error
        end
    end
  end

  defp join_or_reactivate_member(party, user_id, username) do
    case Repo.get_by(Member, party_id: party.id, user_id: user_id) do
      nil ->
        %Member{party_id: party.id, user_id: user_id}
        |> Member.changeset(%{username: username})
        |> Repo.insert()

      %Member{banned_at: banned_at} when not is_nil(banned_at) ->
        {:error, :banned}

      member ->
        member
        |> Member.changeset(%{username: username})
        |> Ecto.Changeset.put_change(:left_at, nil)
        |> Repo.update()
    end
  end

  def list_category_proposals(%Party{id: party_id}) do
    from(p in CategoryProposal,
      as: :proposal,
      where: p.party_id == ^party_id and is_nil(p.consumed_at),
      where:
        not exists(
          from(used in CategoryProposal,
            where:
              used.party_id == parent_as(:proposal).party_id and not is_nil(used.consumed_at) and
                fragment(
                  "lower(btrim(?)) = lower(btrim(?))",
                  used.category,
                  parent_as(:proposal).category
                )
          )
        ),
      order_by: [desc: p.id],
      preload: [:member]
    )
    |> Repo.all()
  end

  def list_consumed_category_names(%Party{id: party_id}) do
    from(p in CategoryProposal,
      where: p.party_id == ^party_id and not is_nil(p.consumed_at),
      distinct: true,
      select: p.category
    )
    |> Repo.all()
  end

  def consume_category_proposals(
        %Scope{user: %{id: host_id}},
        %Party{host_id: host_id} = party,
        ids,
        %Jeoparty.Games.Deck{host_id: host_id, id: deck_id}
      ) do
    Repo.transaction(fn ->
      query =
        from(p in CategoryProposal,
          where: p.party_id == ^party.id and p.id in ^ids and is_nil(p.consumed_at)
        )

      {count, _} =
        Repo.update_all(query,
          set: [consumed_at: DateTime.utc_now(:second), consumed_deck_id: deck_id]
        )

      if count == length(ids), do: :ok, else: Repo.rollback(:proposals_changed)
    end)
  end

  def consume_category_proposals(_, _, _, _), do: {:error, :not_host}

  def propose_category(%Scope{user: user}, %Party{id: party_id}, attrs) do
    party = Repo.get(Party, party_id)
    member = party && member_for_user(party, user.id)

    if party && is_nil(party.closed_at) && not party.game_started && not party.game_armed &&
         member do
      case %CategoryProposal{party_id: party.id, member_id: member.id}
           |> CategoryProposal.changeset(attrs)
           |> validate_unused_category(party.id)
           |> Repo.insert() do
        {:ok, proposal} ->
          broadcast(party, :changed)
          {:ok, proposal}

        error ->
          error
      end
    else
      {:error, :not_available}
    end
  end

  defp validate_unused_category(%Ecto.Changeset{valid?: true} = changeset, party_id) do
    category = Ecto.Changeset.get_field(changeset, :category)

    used? =
      Repo.exists?(
        from(p in CategoryProposal,
          where:
            p.party_id == ^party_id and not is_nil(p.consumed_at) and
              fragment("lower(btrim(?)) = lower(btrim(?))", p.category, ^category)
        )
      )

    if used?,
      do:
        Ecto.Changeset.add_error(
          changeset,
          :category,
          "has already been used in a deck for this party"
        ),
      else: changeset
  end

  defp validate_unused_category(changeset, _party_id), do: changeset

  def list_members(%Party{id: id}), do: list_members(id)

  def list_members(id) do
    Member
    |> join(:inner, [m], p in Party, on: p.id == m.party_id)
    |> join(:left, [m, p], c in Click,
      on:
        c.member_id == m.id and
          c.party_id == m.party_id and c.false_start == false and
          (is_nil(p.started_at) or c.clicked_at >= p.started_at)
    )
    |> join(:left, [m, _p, _c], r in Round, on: r.winner_member_id == m.id)
    |> where([m], m.party_id == ^id and is_nil(m.left_at))
    |> group_by([m], m.id)
    |> order_by([m], desc: m.clicks, asc: m.inserted_at)
    |> preload(:user)
    |> select_merge([m, _p, c, r], %{
      last_clicked_at: max(c.clicked_at),
      score: fragment("count(distinct ?)", r.id),
      rank: fragment("row_number() over (order by ? desc, ? asc)", m.clicks, m.inserted_at)
    })
    |> Repo.all()
  end

  def list_banned_members(%Party{id: id}) do
    from(m in Member,
      where: m.party_id == ^id and not is_nil(m.banned_at),
      order_by: [desc: m.banned_at],
      preload: [:user]
    )
    |> Repo.all()
  end

  def first_click(%Party{} = party) do
    if party.game_mode == "fastest_finger" do
      party
      |> list_fastest_finger_results()
      |> Enum.find(& &1.clicked_at)
    end
  end

  def first_click(party_id) do
    Party |> Repo.get!(party_id) |> first_click()
  end

  def list_fastest_finger_results(%Party{} = party) do
    if party.game_mode == "fastest_finger" and results_available?(party) do
      do_list_fastest_finger_results(party)
    else
      []
    end
  end

  def list_fastest_finger_results(party_id) do
    Party |> Repo.get!(party_id) |> list_fastest_finger_results()
  end

  defp do_list_fastest_finger_results(party) do
    round_number = results_round_number(party)
    started_at = round_started_at(party, round_number)

    from(c in Click,
      join: m in assoc(c, :member),
      join: u in assoc(m, :user),
      where: c.party_id == ^party.id and c.round_number == ^round_number,
      order_by: [asc: c.clicked_at, asc: c.id],
      select: %{
        click_id: c.id,
        id: m.id,
        user_id: m.user_id,
        username: m.username,
        avatar: u.avatar,
        clicked_at: c.clicked_at,
        false_start: c.false_start
      }
    )
    |> Repo.all()
    |> Enum.group_by(& &1.id)
    |> Enum.map(fn {_member_id, clicks} -> fastest_finger_result(clicks, started_at) end)
    |> Enum.sort_by(fn result ->
      {is_nil(result.reaction_ms), result.reaction_ms || 0, result.clicked_at, result.click_id}
    end)
  end

  def current_fastest_finger_result(%Party{} = party, user_id) do
    party
    |> list_fastest_finger_results()
    |> Enum.find(&(&1.user_id == user_id))
  end

  defp results_available?(%Party{game_armed: true}), do: true
  defp results_available?(%Party{round_number: round_number}), do: round_number > 0

  defp results_round_number(%Party{game_armed: true, round_number: round_number}),
    do: round_number + 1

  defp results_round_number(%Party{round_number: round_number}), do: round_number

  defp round_started_at(%Party{game_started: true, started_at: started_at}, _round_number),
    do: started_at

  defp round_started_at(%Party{id: party_id}, round_number) do
    case Repo.get_by(Round, party_id: party_id, round_number: round_number) do
      nil -> nil
      round -> round.started_at
    end
  end

  defp fastest_finger_result(clicks, started_at) do
    false_start = Enum.find(clicks, & &1.false_start)
    valid_click = Enum.find(clicks, &(not &1.false_start))
    penalty_ms = if false_start, do: @false_start_penalty_ms, else: 0

    reaction_ms =
      if valid_click && started_at do
        div(DateTime.diff(valid_click.clicked_at, started_at, :microsecond), 1_000) +
          penalty_ms
      end

    sample = valid_click || false_start

    %{
      id: sample.id,
      user_id: sample.user_id,
      username: sample.username,
      avatar: sample.avatar,
      click_id: sample.click_id,
      clicked_at: valid_click && valid_click.clicked_at,
      false_start: not is_nil(false_start),
      penalty_ms: penalty_ms,
      reaction_ms: reaction_ms
    }
  end

  def click_race_round_clicks(%Party{id: party_id}, round_number) do
    from(c in Click,
      where: c.party_id == ^party_id and c.round_number == ^round_number,
      select: {c.member_id, c.false_start}
    )
    |> Repo.all()
    |> Enum.reduce(%{}, fn {member_id, false_start}, totals ->
      change = if false_start, do: -@click_race_false_start_penalty, else: 1
      Map.update(totals, member_id, change, &(&1 + change))
    end)
  end

  def click_race_finishers(%Party{} = party) do
    clicks =
      from(c in Click,
        where: c.party_id == ^party.id and c.round_number == ^party.round_number,
        order_by: [asc: c.clicked_at, asc: c.id],
        select: {c.member_id, c.false_start}
      )
      |> Repo.all()

    {_totals, finishers} =
      Enum.reduce(clicks, {%{}, []}, fn {member_id, false_start}, {totals, finishers} ->
        change = if false_start, do: -@click_race_false_start_penalty, else: 1
        total = Map.get(totals, member_id, 0) + change

        finishers =
          if total == party.click_race_target, do: [member_id | finishers], else: finishers

        {Map.put(totals, member_id, total), finishers}
      end)

    Enum.reverse(finishers)
  end

  def member_for_user(%Party{id: party_id}, user_id), do: member_for_user(party_id, user_id)

  def member_for_user(party_id, user_id) do
    from(m in Member,
      where: m.party_id == ^party_id and m.user_id == ^user_id and is_nil(m.left_at)
    )
    |> Repo.one()
  end

  def banned?(%Party{id: party_id}, user_id) do
    from(m in Member,
      where: m.party_id == ^party_id and m.user_id == ^user_id and not is_nil(m.banned_at),
      select: true
    )
    |> Repo.exists?()
  end

  def last_used_player_name(user_id) do
    from(m in Member,
      where: m.user_id == ^user_id,
      order_by: [desc: m.updated_at],
      limit: 1,
      select: m.username
    )
    |> Repo.one()
  end

  def latest_click_at(%Party{} = party, user_id) do
    query =
      from(c in Click,
        join: m in Member,
        on: m.id == c.member_id,
        where:
          c.party_id == ^party.id and m.user_id == ^user_id and
            c.false_start == false,
        select: max(c.clicked_at)
      )

    query =
      if party.started_at do
        where(query, [c, _m], c.clicked_at >= ^party.started_at)
      else
        query
      end

    Repo.one(query)
  end

  def change_member_username(%Party{} = party, user_id, attrs \\ %{}) do
    member = member_for_user(party, user_id) || %Member{party_id: party.id, user_id: user_id}
    Member.changeset(member, attrs)
  end

  def update_member_username(%Party{} = party, user_id, attrs) do
    case member_for_user(party, user_id) do
      nil ->
        {:error, :not_a_member}

      member ->
        case Repo.update(Member.changeset(member, attrs)) do
          {:ok, _updated_member} = result ->
            broadcast(party, :changed)
            result

          error ->
            error
        end
    end
  end

  def change_game_settings(%Party{} = party, attrs \\ %{}),
    do: Party.settings_changeset(party, attrs)

  def update_game_settings(%Party{} = party, host_user_id, attrs) do
    if host?(party, host_user_id) and not party.game_started do
      party
      |> Party.settings_changeset(attrs)
      |> Repo.update()
      |> broadcast_result()
    else
      {:error, :not_available}
    end
  end

  def enqueue_game(%Party{} = party, host_user_id, game_mode, deck_id \\ nil) do
    cond do
      not host?(party, host_user_id) ->
        {:error, :not_host}

      game_mode not in game_modes() ->
        {:error, :invalid_game_mode}

      true ->
        with {:ok, entry} <- queue_entry(game_mode, deck_id, host_user_id) do
          party
          |> Ecto.Changeset.change(game_queue: party.game_queue ++ [entry])
          |> Repo.update()
          |> broadcast_result()
        end
    end
  end

  defp queue_entry("jeopardy", deck_id, host_id) do
    with {id, ""} <- Integer.parse(to_string(deck_id || "")),
         %Jeoparty.Games.Deck{} <-
           Repo.get_by(Jeoparty.Games.Deck, id: id, host_id: host_id, status: "published") do
      {:ok, "jeopardy:#{id}"}
    else
      _ -> {:error, :deck_not_found}
    end
  end

  defp queue_entry(mode, _deck_id, _host_id), do: {:ok, mode}

  def queued_game("jeopardy:" <> id) do
    case Integer.parse(id) do
      {deck_id, ""} when deck_id > 0 -> {"jeopardy", deck_id}
      _ -> {"jeopardy", nil}
    end
  end

  def queued_game(mode), do: {mode, nil}

  def remove_queued_game(%Party{} = party, host_user_id, index) do
    if host?(party, host_user_id) and index >= 0 and index < length(party.game_queue) do
      party
      |> Ecto.Changeset.change(game_queue: List.delete_at(party.game_queue, index))
      |> Repo.update()
      |> broadcast_result()
    else
      {:error, :not_found}
    end
  end

  def start_game(%Party{} = party, host_user_id, game_mode \\ nil) do
    game_mode = game_mode || party.game_mode

    cond do
      not host?(party, host_user_id) ->
        {:error, :not_host}

      party.game_started or party.game_armed ->
        {:error, :round_in_progress}

      game_mode == "recently_knighted" and party.match_status == "complete" ->
        {:error, :match_complete}

      game_mode not in game_modes() ->
        {:error, :invalid_game_mode}

      true ->
        party
        |> Ecto.Changeset.change(
          game_mode: game_mode,
          game_armed: true,
          started_at: nil,
          battle_state: battle_state_for_new_round(party, game_mode)
        )
        |> Repo.update()
        |> broadcast_result()
    end
  end

  def prepare_next_game(%Party{} = party, host_user_id) do
    case party.game_queue do
      [entry | remaining] ->
        {game_mode, deck_id} = queued_game(entry)
        queued_party = queued_game_party(party, game_mode, deck_id)

        if host?(party, host_user_id) and not party.game_started and not party.game_armed and
             game_ready?(queued_party, game_mode) do
          party
          |> Ecto.Changeset.change(
            game_mode: game_mode,
            game_deck_id: queued_party.game_deck_id,
            game_queue: remaining,
            game_armed: true,
            started_at: nil,
            battle_state: battle_state_for_new_round(party, game_mode)
          )
          |> Repo.update()
          |> broadcast_result()
        else
          {:error, :not_available}
        end

      [] ->
        {:error, :empty_queue}
    end
  end

  def cancel_game(%Party{} = party, host_user_id) do
    if host?(party, host_user_id) do
      party.id
      |> cancel_game_transaction()
      |> broadcast_result()
    else
      {:error, :not_host}
    end
  end

  def skip_to_next_game(%Party{} = party, host_user_id) do
    if host?(party, host_user_id) do
      party.id
      |> skip_to_next_game_transaction()
      |> broadcast_result()
    else
      {:error, :not_host}
    end
  end

  defp cancel_game_transaction(party_id) do
    Repo.transaction(fn ->
      party = Repo.get!(Party, party_id)

      if party.game_started or party.game_armed do
        cancel_current_game!(party)
      else
        Repo.rollback(:not_in_progress)
      end
    end)
  end

  defp skip_to_next_game_transaction(party_id) do
    Repo.transaction(fn ->
      party = Repo.get!(Party, party_id)

      case party.game_queue do
        [game_mode | remaining] ->
          prepare_next_game(party, game_mode, remaining)

        [] ->
          Repo.rollback(:empty_queue)
      end
    end)
  end

  defp prepare_next_game(party, entry, remaining) do
    {game_mode, deck_id} = queued_game(entry)
    queued_party = queued_game_party(party, game_mode, deck_id)

    if (party.game_started or party.game_armed) and game_ready?(queued_party, game_mode) do
      party
      |> cancel_current_game!()
      |> Ecto.Changeset.change(
        game_mode: game_mode,
        game_deck_id: queued_party.game_deck_id,
        game_queue: remaining,
        game_armed: true,
        started_at: nil,
        battle_state: battle_state_for_new_round(party, game_mode)
      )
      |> Repo.update!()
    else
      Repo.rollback(:not_available)
    end
  end

  defp cancel_current_game!(party) do
    now = DateTime.utc_now()

    if party.game_started do
      close_open_rounds(party, now)
      record_cancelled_round_winner!(party, now)
      reset_round_clicks(party)
    end

    party
    |> Ecto.Changeset.change(
      game_started: false,
      game_armed: false,
      started_at: now,
      match_status:
        if(party.game_mode == "recently_knighted", do: "lobby", else: party.match_status)
    )
    |> Repo.update!()
  end

  defp record_cancelled_round_winner!(party, ended_at) do
    winner =
      case round_winner(party) do
        nil -> nil
        member -> Repo.preload(member, :user)
      end

    Repo.get_by!(Round, party_id: party.id, round_number: party.round_number)
    |> Ecto.Changeset.change(round_winner_attrs(party, winner, ended_at))
    |> Repo.update!()
  end

  defp game_ready?(%Party{game_deck_id: nil}, "jeopardy"), do: false

  defp game_ready?(%Party{game_deck_id: id, host_id: host_id}, "jeopardy"),
    do:
      not is_nil(Repo.get_by(Jeoparty.Games.Deck, id: id, host_id: host_id, status: "published"))

  defp game_ready?(_party, _game_mode), do: true

  defp queued_game_party(party, "jeopardy", deck_id) when not is_nil(deck_id),
    do: %{party | game_deck_id: deck_id}

  defp queued_game_party(party, _game_mode, _deck_id), do: party

  defp battle_state_for_new_round(party, "recently_knighted"),
    do: RecentlyKnighted.new_state(list_members(party), party.round_number + 1, party.id)

  defp battle_state_for_new_round(party, _game_mode), do: party.battle_state

  def begin_delayed_start(%Party{id: party_id}, host_user_id) do
    now = DateTime.utc_now()

    query =
      from(p in Party,
        where:
          p.id == ^party_id and p.host_id == ^host_user_id and p.game_armed == true and
            p.game_started == false and is_nil(p.started_at) and
            p.game_mode in ["fastest_finger", "click_race"],
        update: [set: [started_at: ^now]],
        select: p
      )

    case Repo.update_all(query, []) do
      {1, [party]} ->
        broadcast(party, :changed)
        {:ok, party}

      _ ->
        {:error, :not_ready}
    end
  end

  def go_game(%Party{} = party, host_user_id) do
    party = Repo.get!(Party, party.id)

    if host?(party, host_user_id) and party.game_armed and not party.game_started do
      now = DateTime.utc_now()

      result =
        Repo.transaction(fn ->
          {:ok, started_party} =
            party
            |> Ecto.Changeset.change(
              game_started: true,
              game_armed: false,
              started_at: now,
              round_number: party.round_number + 1,
              match_status:
                if(party.game_mode == "recently_knighted", do: "active", else: party.match_status),
              battle_state:
                if(party.game_mode == "recently_knighted",
                  do:
                    RecentlyKnighted.new_state(
                      list_members(party),
                      party.round_number + 1,
                      party.id
                    ),
                  else: party.battle_state
                )
            )
            |> Repo.update()

          reset_round_clicks(started_party)
          close_open_rounds(started_party, now)

          Repo.insert!(%Round{
            party_id: party.id,
            round_number: started_party.round_number,
            match_number: started_party.match_number,
            game_mode: started_party.game_mode,
            started_at: now
          })

          started_party
        end)

      case result do
        {:ok, started_party} = result ->
          broadcast(started_party, :changed)
          result

        error ->
          error
      end
    else
      {:error, :not_ready}
    end
  end

  def end_round(%Party{} = party, host_user_id) do
    if host?(party, host_user_id) do
      finalize_round(Repo.get!(Party, party.id))
    else
      {:error, :not_host}
    end
  end

  def finalize_round(%Party{game_started: true} = party) do
    now = DateTime.utc_now()

    winner =
      case round_winner(party) do
        nil -> nil
        member -> Repo.preload(member, :user)
      end

    match_wins = match_wins_after(party, winner)
    match_complete? = party.game_mode == "recently_knighted" and match_winner?(match_wins)

    result =
      Repo.transaction(fn ->
        round = Repo.get_by!(Round, party_id: party.id, round_number: party.round_number)

        round
        |> Ecto.Changeset.change(round_winner_attrs(party, winner, now))
        |> Repo.update!()

        {:ok, lobby_party} =
          party
          |> Ecto.Changeset.change(
            round_completion_attrs(party, match_wins, match_complete?, now)
          )
          |> Repo.update()

        Repo.update_all(from(m in Member, where: m.party_id == ^party.id),
          set: [round_clicks: 0]
        )

        lobby_party
      end)

    case result do
      {:ok, lobby_party} = result ->
        broadcast(lobby_party, :changed)
        result

      error ->
        error
    end
  end

  def finalize_round(_party), do: {:error, :round_not_in_progress}

  defp round_completion_attrs(
         %Party{game_mode: "recently_knighted"} = party,
         match_wins,
         false,
         _now
       ) do
    %{
      game_started: false,
      game_armed: true,
      started_at: nil,
      match_wins: match_wins,
      match_status: "lobby",
      battle_state: party.battle_state
    }
  end

  defp round_completion_attrs(party, match_wins, match_complete?, now) do
    %{
      game_started: false,
      game_armed: false,
      started_at: now,
      match_wins: match_wins,
      match_status: if(match_complete?, do: "complete", else: "lobby"),
      battle_state: party.battle_state
    }
  end

  defp reset_round_clicks(%Party{game_mode: "click_race"}), do: :ok

  defp reset_round_clicks(party) do
    Repo.update_all(from(m in Member, where: m.party_id == ^party.id),
      set: [round_clicks: 0]
    )
  end

  defp close_open_rounds(%Party{id: party_id}, ended_at) do
    Repo.update_all(
      from(r in Round, where: r.party_id == ^party_id and is_nil(r.ended_at)),
      set: [ended_at: ended_at, updated_at: DateTime.truncate(ended_at, :second)]
    )
  end

  defp round_winner(%Party{game_mode: "fastest_finger"} = party) do
    case Enum.find(list_fastest_finger_results(party), & &1.clicked_at) do
      nil -> nil
      result -> Repo.get(Member, result.id)
    end
  end

  defp round_winner(%Party{game_mode: "jeopardy"} = party) do
    with {:ok, session} <- Jeoparty.Games.ensure_session(party),
         [leader | _] <- Jeoparty.Games.session_scores(session),
         %Member{} = member <- Repo.get(Member, leader.id) do
      member
    else
      _ -> nil
    end
  end

  defp round_winner(%Party{game_mode: "recently_knighted"} = party) do
    case RecentlyKnighted.winning_member_id(party.battle_state) do
      nil -> nil
      member_id -> Repo.get(Member, member_id)
    end
  end

  defp round_winner(%Party{game_mode: "click_race"} = party) do
    case click_race_finishers(party) do
      [member_id | _] -> Repo.get(Member, member_id)
      [] -> round_click_leader(party)
    end
  end

  defp round_winner(%Party{} = party) do
    round_click_leader(party)
  end

  defp round_click_leader(party) do
    from(m in Member,
      where: m.party_id == ^party.id and m.round_clicks > 0,
      order_by: [desc: m.round_clicks, asc: m.inserted_at],
      limit: 1
    )
    |> Repo.one()
  end

  defp round_winner_attrs(party, nil, ended_at),
    do: %{ended_at: ended_at, winner_team: round_winner_team(party)}

  defp round_winner_attrs(party, winner, ended_at) do
    %{
      ended_at: ended_at,
      winner_member_id: winner.id,
      winner_username: winner.username,
      winner_avatar: winner.user && winner.user.avatar,
      winner_team: round_winner_team(party),
      winner_clicks: winner.round_clicks,
      winner_score: Scoring.score_round(party, winner)
    }
  end

  defp round_winner_team(%{
         game_mode: "recently_knighted",
         battle_state: %{"winner_team" => winner_team}
       })
       when is_binary(winner_team),
       do: winner_team

  defp round_winner_team(_party), do: nil

  def match_wins(%Party{match_wins: wins}), do: wins || %{}

  def match_wins_for(%Party{match_wins: wins} = party, user_id) do
    wins = wins || %{}
    user_key = to_string(user_id)

    case knight_team_for_user(party, user_id) do
      nil -> Map.get(wins, user_key, 0)
      team -> Map.get(wins, team, Map.get(wins, user_key, 0))
    end
  end

  def battle_state(%Party{battle_state: state}), do: state || %{}

  def restart_match(%Party{} = party, host_user_id) do
    if host?(party, host_user_id) and not party.game_started and not party.game_armed do
      party
      |> Ecto.Changeset.change(
        match_number: party.match_number + 1,
        match_status: "lobby",
        match_wins: %{},
        battle_state: %{}
      )
      |> Repo.update()
      |> broadcast_result()
    else
      {:error, :not_available}
    end
  end

  defp match_wins_after(
         %{
           game_mode: "recently_knighted",
           match_wins: wins,
           battle_state: %{"winner_team" => "purple"}
         },
         _winner
       ) do
    wins = wins || %{}

    wins
    |> Map.update("red", 1, &(&1 + 1))
    |> Map.update("blue", 1, &(&1 + 1))
  end

  defp match_wins_after(%Party{match_wins: wins}, nil), do: wins || %{}

  defp match_wins_after(
         %Party{game_mode: "recently_knighted", match_wins: wins} = party,
         winner
       ) do
    wins = wins || %{}
    key = round_winner_team(party) || to_string(winner.user_id)
    Map.update(wins, key, 1, &(&1 + 1))
  end

  defp match_wins_after(%Party{match_wins: wins}, _winner), do: wins || %{}

  defp match_winner?(wins), do: Enum.any?(wins, fn {_user_id, count} -> count >= 2 end)

  defp knight_team_for_user(%Party{game_mode: "recently_knighted"} = party, user_id) do
    party
    |> battle_state()
    |> Map.get("players", %{})
    |> Map.values()
    |> Enum.find_value(fn player ->
      if player["user_id"] == user_id, do: player["team"]
    end)
  end

  defp knight_team_for_user(_party, _user_id), do: nil

  def host?(%Party{host_id: host_id}, user_id), do: host_id == user_id

  def kick_member(%Party{host_id: host_id} = party, host_user_id, member_id)
      when host_id == host_user_id do
    case Repo.get_by(Member, id: member_id, party_id: party.id) do
      nil ->
        {:error, :not_found}

      member ->
        now = DateTime.utc_now()

        case member
             |> Ecto.Changeset.change(left_at: now, banned_at: now)
             |> Repo.update() do
          {:ok, _member} ->
            broadcast(party, :changed)
            enqueue_activity("kicked", member.id)
            :ok

          error ->
            error
        end
    end
  end

  def kick_member(_party, _host_user_id, _member_id), do: {:error, :not_host}

  def unban_member(%Party{host_id: host_id} = party, host_user_id, member_id)
      when host_id == host_user_id do
    case Repo.get_by(Member, id: member_id, party_id: party.id) do
      %Member{banned_at: banned_at} = member when not is_nil(banned_at) ->
        case member
             |> Ecto.Changeset.change(banned_at: nil)
             |> Repo.update() do
          {:ok, _member} ->
            broadcast(party, :changed)
            :ok

          error ->
            error
        end

      _ ->
        {:error, :not_found}
    end
  end

  def unban_member(_party, _host_user_id, _member_id), do: {:error, :not_host}

  def leave_party(%Party{host_id: user_id} = party, user_id) do
    now = DateTime.utc_now()

    result =
      Repo.transaction(fn ->
        archived_party =
          party
          |> Ecto.Changeset.change(
            closed_at: now,
            game_started: false,
            game_armed: false
          )
          |> Repo.update!()

        Repo.update_all(
          from(m in Member, where: m.party_id == ^party.id and is_nil(m.left_at)),
          set: [left_at: now]
        )

        archived_party
      end)

    case result do
      {:ok, _party} ->
        broadcast(party, :closed)
        {:ok, :closed}

      error ->
        error
    end
  end

  def leave_party(%Party{} = party, user_id) do
    case member_for_user(party, user_id) do
      nil ->
        {:error, :not_a_member}

      member ->
        case member
             |> Ecto.Changeset.change(left_at: DateTime.utc_now())
             |> Repo.update() do
          {:ok, _member} ->
            broadcast(party, :changed)
            {:ok, :left}

          error ->
            error
        end
    end
  end

  def rejoin_party(%Party{} = party, %Scope{user: user}) do
    cond do
      active_party_for_user(user.id) ->
        {:error, :already_in_party}

      party.host_id == user.id ->
        party
        |> Ecto.Changeset.change(closed_at: nil, game_started: false, game_armed: false)
        |> Repo.update()
        |> broadcast_result()

      not is_nil(party.closed_at) ->
        {:error, :party_closed}

      true ->
        restore_membership(party, user.id)
    end
  end

  defp restore_membership(party, user_id) do
    case Repo.get_by(Member, party_id: party.id, user_id: user_id) do
      nil ->
        {:error, :not_a_member}

      %Member{banned_at: banned_at} when not is_nil(banned_at) ->
        {:error, :banned}

      member ->
        member
        |> Ecto.Changeset.change(left_at: nil)
        |> Repo.update()
        |> restore_membership_result(party)
    end
  end

  defp restore_membership_result({:ok, member}, party) do
    broadcast(party, :changed)
    {:ok, party, member}
  end

  defp restore_membership_result(error, _party), do: error

  def increment_click(%Party{id: party_id}, user_id) do
    party = Repo.get!(Party, party_id)

    case host?(party, user_id) do
      true ->
        {:error, :host_cannot_click}

      false ->
        increment_member_click(party, user_id)
    end
  end

  def increment_lobby_click(%Party{id: party_id}, user_id) do
    query =
      from(m in Member,
        join: p in Party,
        on: p.id == m.party_id,
        where:
          m.party_id == ^party_id and m.user_id == ^user_id and is_nil(m.left_at) and
            is_nil(p.closed_at) and p.game_started == false and p.game_armed == false,
        update: [inc: [clicks: 1]],
        select: m
      )

    case Repo.update_all(query, []) do
      {1, [member]} ->
        BroadcastCoalescer.request(party_id)
        {:ok, member}

      _ ->
        {:error, :not_available}
    end
  end

  defp increment_member_click(%Party{game_armed: true, started_at: nil}, _user_id),
    do: {:error, :not_available}

  defp increment_member_click(
         %Party{game_mode: "fastest_finger", game_armed: true} = party,
         user_id
       ),
       do: record_fastest_finger_false_start(party, user_id)

  defp increment_member_click(
         %Party{game_mode: "click_race", game_armed: true} = party,
         user_id
       ),
       do: record_click_race_false_start(party, user_id)

  defp increment_member_click(%Party{game_armed: true}, _user_id), do: {:error, :not_available}

  defp increment_member_click(%Party{} = party, user_id) do
    record_gameplay_click(party, user_id)
  end

  defp record_fastest_finger_false_start(%Party{} = party, user_id) do
    now = DateTime.utc_now()
    round_number = party.round_number + 1

    query = """
    INSERT INTO party_clicks
      (clicked_at, party_id, member_id, round_number, false_start, inserted_at, updated_at)
    SELECT $3, m.party_id, m.id, $4, true, $3, $3
    FROM party_members AS m
    JOIN parties AS p ON p.id = m.party_id
    WHERE m.party_id = $1 AND m.user_id = $2 AND m.left_at IS NULL
      AND p.game_mode = 'fastest_finger' AND p.game_armed = true AND p.game_started = false
      AND p.started_at IS NOT NULL
      AND NOT EXISTS (
        SELECT 1 FROM party_clicks AS prior
        WHERE prior.member_id = m.id AND prior.round_number = $4 AND prior.false_start = true
      )
    RETURNING member_id
    """

    case Repo.query(query, [party.id, user_id, now, round_number]) do
      {:ok, %{num_rows: 1, rows: [[member_id]]}} ->
        broadcast(party, :changed)
        {:ok, %Member{id: member_id}}

      {:ok, %{num_rows: 0}} ->
        {:error, :already_recorded}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp record_click_race_false_start(%Party{} = party, user_id) do
    now = DateTime.utc_now()
    round_number = party.round_number + 1

    query = """
    WITH eligible_member AS (
      SELECT m.id, m.party_id
      FROM party_members AS m
      JOIN parties AS p ON p.id = m.party_id
      WHERE m.party_id = $1 AND m.user_id = $2 AND m.left_at IS NULL
        AND p.game_mode = 'click_race' AND p.game_armed = true AND p.game_started = false
        AND p.started_at IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM party_clicks AS prior
          WHERE prior.member_id = m.id AND prior.round_number = $4 AND prior.false_start = true
        )
      LIMIT 1
    ), inserted AS (
      INSERT INTO party_clicks
        (clicked_at, party_id, member_id, round_number, false_start, inserted_at, updated_at)
      SELECT $3, party_id, id, $4, true, $3, $3
      FROM eligible_member
      RETURNING member_id
    )
    UPDATE party_members AS m
    SET round_clicks = m.round_clicks - $5, updated_at = $3
    FROM inserted AS i
    WHERE m.id = i.member_id
    RETURNING m.id, m.clicks, m.round_clicks
    """

    case Repo.query(query, [
           party.id,
           user_id,
           now,
           round_number,
           @click_race_false_start_penalty
         ]) do
      {:ok, %{num_rows: 1, rows: [[member_id, clicks, round_clicks]]}} ->
        broadcast(party, :changed)
        {:ok, %Member{id: member_id, clicks: clicks, round_clicks: round_clicks}}

      {:ok, %{num_rows: 0}} ->
        {:error, :already_recorded}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp record_gameplay_click(%Party{id: party_id} = party, user_id) do
    now = DateTime.utc_now()

    query = """
    WITH eligible_member AS (
      SELECT m.id, m.party_id
      FROM party_members AS m
      JOIN parties AS p ON p.id = m.party_id
      WHERE m.party_id = $1 AND m.user_id = $2 AND p.host_id <> $2
        AND m.left_at IS NULL AND p.closed_at IS NULL
        AND p.game_started = true AND p.game_armed = false
        AND (
          (p.game_mode = 'click_race' AND m.round_clicks < p.click_race_target) OR
          (p.game_mode <> 'click_race' AND NOT EXISTS (
            SELECT 1 FROM party_clicks AS prior_click
            WHERE prior_click.member_id = m.id
              AND prior_click.round_number = p.round_number
              AND prior_click.false_start = false
          ))
        )
      LIMIT 1
    ), inserted AS (
      INSERT INTO party_clicks
        (clicked_at, party_id, member_id, round_number, false_start, inserted_at, updated_at)
      SELECT $3, party_id, id, $4, false, $3, $3
      FROM eligible_member
      RETURNING member_id
    )
    UPDATE party_members AS m
    SET clicks = m.clicks + 1, round_clicks = m.round_clicks + 1, updated_at = $3
    FROM inserted AS i
    WHERE m.id = i.member_id
    RETURNING m.id, m.clicks, m.round_clicks
    """

    case Repo.query(query, [party_id, user_id, now, party.round_number]) do
      {:ok, %{num_rows: 1, rows: [[member_id, clicks, round_clicks]]}} ->
        notify_gameplay_click(party, round_clicks)

        {:ok, %Member{id: member_id, clicks: clicks, round_clicks: round_clicks}}

      {:ok, %{num_rows: 0}} ->
        {:error, :not_a_member}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp notify_gameplay_click(%Party{game_mode: "click_race"} = party, round_clicks)
       when round_clicks < party.click_race_target,
       do: BroadcastCoalescer.request(party.id)

  defp notify_gameplay_click(party, _round_clicks), do: broadcast(party, :changed)

  def broadcast(%Party{} = party, :knight_changed),
    do: Phoenix.PubSub.broadcast(Jeoparty.PubSub, topic(party), {:knight_changed, party})

  def broadcast(%Party{} = party, event),
    do: Phoenix.PubSub.broadcast(Jeoparty.PubSub, topic(party), {event, party.id})

  def broadcast_gamepad_input(%Party{} = party, input),
    do: Phoenix.PubSub.broadcast(Jeoparty.PubSub, topic(party), {:gamepad_input, party.id, input})

  defp broadcast_result({:ok, party} = result) do
    broadcast(party, :changed)
    result
  end

  defp broadcast_result(error), do: error

  defp normalize_code(code), do: String.upcase(String.trim(code))

  defp generate_code do
    :crypto.strong_rand_bytes(5)
    |> Base.encode32(case: :upper, padding: false)
    |> binary_part(0, 8)
  end

  defp enqueue_activity(action, member_id) do
    %{action: action, member_id: member_id}
    |> ActivityWorker.new()
    |> Jeoparty.Repo.insert()
  end
end
