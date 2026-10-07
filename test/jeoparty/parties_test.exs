defmodule Jeoparty.PartiesTest do
  use Jeoparty.DataCase, async: true

  import Jeoparty.AccountsFixtures

  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games.RecentlyKnighted
  alias Jeoparty.Parties
  alias Jeoparty.Parties.Round
  alias Jeoparty.Repo

  defp eliminate_knight(party, member_id) do
    state = put_in(party.battle_state, ["players", to_string(member_id), "health"], 0)
    state = %{state | "status" => "winner", "winner_team" => "red"}
    Repo.update!(Ecto.Changeset.change(party, battle_state: state))
  end

  test "kicked players remain banned until the host unbans them" do
    host = user_fixture()
    player = user_fixture()
    other_user = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")

    assert :ok = Parties.kick_member(party, host.id, member.id)
    assert Parties.banned?(party, player.id)
    assert [banned_member] = Parties.list_banned_members(party)
    assert banned_member.id == member.id

    assert {:error, :banned} =
             Parties.join_party(Scope.for_user(player), party.code, "Back Again")

    assert {:error, :banned} = Parties.rejoin_party(party, Scope.for_user(player))
    assert {:error, :not_host} = Parties.unban_member(party, other_user.id, member.id)

    assert :ok = Parties.unban_member(party, host.id, member.id)
    refute Parties.banned?(party, player.id)
    assert [] = Parties.list_banned_members(party)

    assert {:ok, rejoined_member} =
             Parties.join_party(Scope.for_user(player), party.code, "Back Again")

    assert rejoined_member.id == member.id
    assert rejoined_member.username == "Back Again"
  end

  test "rejects player clicks before the delayed countdown begins" do
    for game_mode <- ["fastest_finger", "click_race"] do
      host = user_fixture()
      player = user_fixture()
      {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
      {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
      {:ok, party} = Parties.start_game(party, host.id, game_mode)

      assert {:error, :not_available} = Parties.increment_click(party, player.id)
      assert Parties.member_for_user(party, player.id).round_clicks == member.round_clicks
    end
  end

  test "canceling an active game awards the current click-race leader" do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(player), party.code, "Player One")
    {:ok, party} = Parties.start_game(party, host.id, "click_race")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, _member} = Parties.increment_click(party, player.id)

    assert {:ok, canceled_party} = Parties.cancel_game(party, host.id)
    refute canceled_party.game_started
    refute canceled_party.game_armed

    assert [%{ended_at: ended_at, winner_member_id: winner_member_id}] =
             Parties.list_round_history(canceled_party)

    assert ended_at
    assert winner_member_id == Parties.member_for_user(canceled_party, player.id).id
    assert [_winner] = Parties.list_winner_leaderboard(canceled_party)
  end

  test "skipping an active game cancels it and prepares the next queued game" do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})
    {:ok, party} = Parties.start_game(party, host.id, "click_race")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, party} = Parties.enqueue_game(party, host.id, "fastest_finger")

    assert {:ok, next_party} = Parties.skip_to_next_game(party, host.id)
    refute next_party.game_started
    assert next_party.game_armed
    assert next_party.game_mode == "fastest_finger"
    assert next_party.game_queue == []

    assert [%{ended_at: ended_at, winner_member_id: nil}] = Parties.list_round_history(next_party)
    assert ended_at
  end

  test "starting a round closes an older open round without a winner" do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Quiz night"})

    abandoned_round =
      Repo.insert!(%Round{
        party_id: party.id,
        round_number: 0,
        game_mode: "fastest_finger",
        started_at: DateTime.add(DateTime.utc_now(), -60, :second)
      })

    {:ok, party} = Parties.start_game(party, host.id, "click_race")
    {:ok, started_party} = Parties.go_game(party, host.id)

    assert [current_round, closed_round] = Parties.list_round_history(started_party)
    assert current_round.round_number == 1
    assert is_nil(current_round.ended_at)
    assert closed_round.id == abandoned_round.id
    assert closed_round.ended_at == started_party.started_at
    assert is_nil(closed_round.winner_member_id)
    assert is_nil(closed_round.winner_username)
  end

  test "knight controller inputs update the shared player state" do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    {:ok, party} = RecentlyKnighted.input(party, player.id, "right")
    player_state = party.battle_state["players"][to_string(member.id)]

    assert player_state["x"] == 23
    assert player_state["last_action"] == "right"

    {:ok, party} = RecentlyKnighted.input(party, player.id, "y")
    assert party.battle_state["players"][to_string(member.id)]["weapon"] == "bow"
  end

  test "a full-strength knight stick update advances 2.4 arena units" do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)
    :ok = Phoenix.PubSub.subscribe(Jeoparty.PubSub, Parties.topic(party))
    party_id = party.id

    before_x = party.battle_state["players"][to_string(member.id)]["x"]
    {:ok, party} = RecentlyKnighted.joystick(party, player.id, 1.0, 0.0)
    after_x = party.battle_state["players"][to_string(member.id)]["x"]

    assert_in_delta after_x - before_x, 2.4, 0.01
    assert_receive {:knight_changed, %{id: ^party_id}}
  end

  test "a sword hit damages a nearby opposing knight" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, first_member} = Parties.join_party(Scope.for_user(first_player), party.code, "First")
    {:ok, second_member} = Parties.join_party(Scope.for_user(second_player), party.code, "Second")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    party =
      Enum.reduce(1..16, party, fn _, party ->
        {:ok, party} = RecentlyKnighted.input(party, second_player.id, "left")
        party
      end)

    {:ok, party} = RecentlyKnighted.input(party, first_player.id, "a")

    assert party.battle_state["players"][to_string(first_member.id)]["last_action"] == "attack"
    assert party.battle_state["players"][to_string(second_member.id)]["health"] == 75
  end

  test "knight weapons only damage targets in their facing direction" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _first_member} = Parties.join_party(Scope.for_user(first_player), party.code, "First")
    {:ok, second_member} = Parties.join_party(Scope.for_user(second_player), party.code, "Second")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    party =
      Enum.reduce(1..16, party, fn _, party ->
        {:ok, party} = RecentlyKnighted.input(party, second_player.id, "left")
        party
      end)

    {:ok, party} = RecentlyKnighted.input(party, first_player.id, "left")
    {:ok, party} = RecentlyKnighted.input(party, first_player.id, "a")

    assert party.battle_state["players"][to_string(second_member.id)]["health"] == 100
  end

  test "knight bodies collide at their reduced spacing instead of passing through" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, first_member} = Parties.join_party(Scope.for_user(first_player), party.code, "First")
    {:ok, second_member} = Parties.join_party(Scope.for_user(second_player), party.code, "Second")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    party =
      Enum.reduce(1..30, party, fn _, party ->
        {:ok, party} = RecentlyKnighted.input(party, second_player.id, "left")
        party
      end)

    first = party.battle_state["players"][to_string(first_member.id)]
    second = party.battle_state["players"][to_string(second_member.id)]
    assert second["x"] - first["x"] >= 6
  end

  test "bow draw-and-release fires a projectile and heal restores health" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, first_member} = Parties.join_party(Scope.for_user(first_player), party.code, "First")
    {:ok, second_member} = Parties.join_party(Scope.for_user(second_player), party.code, "Second")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, party} = RecentlyKnighted.input(party, first_player.id, "y")

    party =
      Enum.reduce(1..16, party, fn _, party ->
        {:ok, party} = RecentlyKnighted.input(party, second_player.id, "left")
        party
      end)

    {:ok, party} = RecentlyKnighted.input(party, first_player.id, "a")

    assert is_binary(
             party.battle_state["players"][to_string(first_member.id)]["bow_draw_started_at"]
           )

    {:ok, party} = RecentlyKnighted.input(party, first_player.id, "a_release")

    assert party.battle_state["players"][to_string(second_member.id)]["health"] == 90
    assert party.battle_state["last_event"]["type"] == "projectile"
    assert party.battle_state["last_event"]["weapon"] == "bow"
    assert party.battle_state["last_event"]["attacker_x"] == 20

    {:ok, party} = RecentlyKnighted.input(party, second_player.id, "x")
    second_state = party.battle_state["players"][to_string(second_member.id)]
    assert second_state["health"] == 100
    assert second_state["last_action"] == "heal"
  end

  test "eliminating a team broadcasts the winner before closing the knight round" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, first_member} = Parties.join_party(Scope.for_user(first_player), party.code, "First")
    {:ok, second_member} = Parties.join_party(Scope.for_user(second_player), party.code, "Second")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    state = put_in(party.battle_state, ["players", to_string(second_member.id), "health"], 0)
    Repo.update!(Ecto.Changeset.change(party, battle_state: state))

    {:ok, updated_party} =
      RecentlyKnighted.input(Parties.get_party_by_code(party.code), first_player.id, "right")

    assert updated_party.game_started
    assert updated_party.battle_state["winner_team"] == "red"

    {:ok, updated_party} = RecentlyKnighted.finalize_round(updated_party)
    assert updated_party.game_started == false
    assert updated_party.game_armed
    assert updated_party.match_status == "lobby"
    assert updated_party.match_wins["red"] == 1
    assert Parties.match_wins_for(updated_party, first_player.id) == 1
    assert Parties.match_wins_for(updated_party, second_player.id) == 0
    assert updated_party.battle_state["winner_team"] == "red"
    assert updated_party.battle_state["player_stats"]

    assert [%{winner_member_id: winner_id, winner_team: "red"}] =
             Parties.list_round_history(updated_party)

    assert winner_id == first_member.id
  end

  test "recently knighted is best of three and completes when a team wins twice" do
    host = user_fixture()
    red_player = user_fixture()
    blue_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _red_member} = Parties.join_party(Scope.for_user(red_player), party.code, "Red")
    {:ok, blue_member} = Parties.join_party(Scope.for_user(blue_player), party.code, "Blue")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    party = eliminate_knight(party, blue_member.id)
    {:ok, party} = RecentlyKnighted.finalize_round(party)

    assert party.game_armed
    refute party.game_started
    assert party.match_wins == %{"red" => 1}

    {:ok, party} = Parties.go_game(party, host.id)
    assert party.battle_state["winner_team"] == nil
    party = eliminate_knight(party, blue_member.id)
    {:ok, party} = RecentlyKnighted.finalize_round(party)

    refute party.game_armed
    refute party.game_started
    assert party.match_status == "complete"
    assert party.match_wins == %{"red" => 2}
    assert {:error, :match_complete} = Parties.start_game(party, host.id, "recently_knighted")
  end

  test "the host can summon one dragon and players can damage it" do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    unobstructed_state = put_in(party.battle_state, ["map", "obstacles"], [])
    party = Repo.update!(Ecto.Changeset.change(party, battle_state: unobstructed_state))

    {:ok, party} = RecentlyKnighted.summon_dragon(party, host.id)
    assert party.battle_state["dragon"]["health"] == 1_200
    assert {:error, :not_available} = RecentlyKnighted.summon_dragon(party, host.id)

    dragon = party.battle_state["dragon"]
    member_key = to_string(member.id)

    attack_ready_state =
      party.battle_state
      |> put_in(["players", member_key, "x"], dragon["x"] + 8)
      |> put_in(["players", member_key, "y"], dragon["y"])
      |> put_in(["players", member_key, "facing_x"], -1.0)
      |> put_in(["players", member_key, "facing_y"], 0.0)

    party = Repo.update!(Ecto.Changeset.change(party, battle_state: attack_ready_state))

    {:ok, party} = RecentlyKnighted.input(party, player.id, "a")
    assert party.battle_state["dragon"]["health"] == 1_199
    assert party.battle_state["last_event"]["type"] == "dragon_hit"
    assert party.battle_state["last_event"]["dragon_armor"] == "guarded"
  end

  test "defeating the dragon awards a match win to both teams" do
    host = user_fixture()
    red_player = user_fixture()
    blue_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(red_player), party.code, "Red Knight")
    {:ok, _member} = Parties.join_party(Scope.for_user(blue_player), party.code, "Blue Knight")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)

    shared_victory =
      party.battle_state
      |> Map.put("status", "winner")
      |> Map.put("winner_team", "purple")
      |> put_in(["dragon"], %{"status" => "defeated", "health" => 0})

    party = Repo.update!(Ecto.Changeset.change(party, battle_state: shared_victory))
    assert {:ok, party} = RecentlyKnighted.finalize_round(party)

    assert party.match_wins == %{"blue" => 1, "red" => 1}
    assert Parties.match_wins_for(party, red_player.id) == 1
    assert Parties.match_wins_for(party, blue_player.id) == 1
    assert [%{winner_team: "purple", winner_member_id: nil}] = Parties.list_round_history(party)
  end

  test "arming a new knight round clears the prior winner and summoned dragon" do
    host = user_fixture()
    first_player = user_fixture()
    second_player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, _member} = Parties.join_party(Scope.for_user(first_player), party.code, "First")
    {:ok, _member} = Parties.join_party(Scope.for_user(second_player), party.code, "Second")

    stale_state = %{
      "players" => %{},
      "winner_team" => "blue",
      "status" => "winner",
      "dragon" => %{"status" => "active", "health" => 300, "x" => 50, "y" => 18}
    }

    party = Repo.update!(Ecto.Changeset.change(party, battle_state: stale_state))
    assert {:ok, armed_party} = Parties.start_game(party, host.id, "recently_knighted")

    assert armed_party.game_armed
    assert armed_party.battle_state["winner_team"] == nil
    assert armed_party.battle_state["status"] == "active"
    refute Map.has_key?(armed_party.battle_state, "dragon")
    assert map_size(armed_party.battle_state["players"]) == 2
  end

  test "dragon attacks telegraph and blocked strikes deal no damage" do
    host = user_fixture()
    player = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Knight night"})
    {:ok, member} = Parties.join_party(Scope.for_user(player), party.code, "Knight")
    {:ok, party} = Parties.start_game(party, host.id, "recently_knighted")
    {:ok, party} = Parties.go_game(party, host.id)
    {:ok, party} = RecentlyKnighted.summon_dragon(party, host.id)
    {:ok, party} = RecentlyKnighted.begin_dragon_attack(party)

    assert party.battle_state["dragon"]["phase"] == "telegraph"
    assert party.battle_state["dragon"]["target_key"] == to_string(member.id)

    {:ok, party} = RecentlyKnighted.input(party, player.id, "b")
    {:ok, party} = RecentlyKnighted.resolve_dragon_attack(party)
    player_state = party.battle_state["players"][to_string(member.id)]
    assert player_state["health"] == 100
    assert party.battle_state["last_event"]["type"] == "dragon_strike"
  end
end
