defmodule Jeoparty.Games.RecentlyKnightedTest do
  use ExUnit.Case, async: true

  alias Jeoparty.Accounts.User
  alias Jeoparty.Games.RecentlyKnighted
  alias Jeoparty.Games.RecentlyKnighted.Maps
  alias Jeoparty.Parties.Member

  test "builds alternating teams with independent player state" do
    state = RecentlyKnighted.new_state([member(1, "Red"), member(2, "Blue")])

    assert state["status"] == "active"
    assert state["players"]["1"]["team"] == "red"
    assert state["players"]["1"]["x"] == 20
    assert state["players"]["2"]["team"] == "blue"
    assert state["players"]["2"]["x"] == 80

    assert state["player_stats"]["1"] == %{
             "kills" => 0,
             "deaths" => 0,
             "damage_given" => 0,
             "damage_taken" => 0
           }

    assert state["team_stats"]["red"] == %{
             "kills" => 0,
             "deaths" => 0,
             "damage_given" => 0,
             "damage_taken" => 0
           }
  end

  test "selects maps randomly per round while keeping every client's choice deterministic" do
    map_ids = Enum.map(1..20, &Maps.for_round(&1, 12)["id"])
    assert "open_field" in map_ids
    assert "river_bridge" in map_ids
    assert Maps.for_round(7, 12) == Maps.for_round(7, 12)

    assert %{"id" => "open_field", "obstacles" => walls} = Maps.open_field(12)
    assert [_, _, _, _] = walls
    assert Enum.all?(walls, &(&1["kind"] == "stone_wall" and &1["blocks_attacks"]))

    assert %{"id" => "river_bridge", "bridge" => bridge_geometry} = bridge = Maps.bridge()
    assert bridge_geometry["height"] == 16

    bridge_top = bridge_geometry["y"]
    bridge_bottom = bridge_top + bridge_geometry["height"]

    assert Maps.lethal_position?(bridge, 50, bridge_top)
    refute Maps.lethal_position?(bridge, 50, bridge_top + 0.1)
    refute Maps.lethal_position?(bridge, 50, bridge_bottom - 0.1)
    assert Maps.lethal_position?(bridge, 50, bridge_bottom)
  end

  test "falling into the river is fatal while arrows can cross and swords cannot" do
    red = member(1, "Red")
    blue = member(2, "Blue")
    bridge = Maps.bridge()
    north_bank_red = %{"x" => 40, "y" => 30}
    north_bank_blue = %{"x" => 60, "y" => 30}

    assert Maps.clear_attack_path?(bridge, north_bank_red, north_bank_blue, "bow")
    refute Maps.clear_attack_path?(bridge, north_bank_red, north_bank_blue, "sword")

    fallen =
      RecentlyKnighted.new_state([red, blue])
      |> Map.put("map", bridge)
      |> put_in(["players", "1", "x"], 42)
      |> put_in(["players", "1", "y"], 30)
      |> RecentlyKnighted.move(red, 1.0, 0.0)

    assert fallen["players"]["1"]["health"] == 0
    assert fallen["players"]["1"]["last_action"] == "river_fall"
    assert fallen["last_event"]["type"] == "river_fall"
    assert fallen["winner_team"] == "blue"
  end

  test "stone walls block movement and attacks" do
    attacker = member(1, "Attacker")
    defender = member(2, "Defender")

    wall = %{
      "id" => "test-wall",
      "kind" => "stone_wall",
      "x" => 25,
      "y" => 45,
      "width" => 2,
      "height" => 10,
      "blocks_attacks" => true
    }

    state =
      RecentlyKnighted.new_state([attacker, defender])
      |> put_in(["map", "obstacles"], [wall])
      |> put_in(["players", "2", "x"], 32)

    attacked = RecentlyKnighted.transition(state, attacker, "a")
    assert attacked["players"]["2"]["health"] == 100

    movement_wall = %{wall | "x" => 35, "y" => 42}

    blocked =
      state
      |> put_in(["map", "obstacles"], [movement_wall])
      |> put_in(["players", "1", "x"], 30.0)
      |> RecentlyKnighted.move(attacker, 1.0, 0.0)

    assert blocked["players"]["1"]["x"] == 30.0
  end

  test "arrows visibly stop at a stone wall" do
    archer = member(1, "Archer")

    wall = %{
      "id" => "test-wall",
      "kind" => "stone_wall",
      "x" => 25,
      "y" => 45,
      "width" => 3,
      "height" => 10,
      "blocks_attacks" => true
    }

    fired =
      RecentlyKnighted.new_state([archer])
      |> put_in(["map", "obstacles"], [wall])
      |> RecentlyKnighted.transition(archer, "y")
      |> RecentlyKnighted.transition(archer, "a")
      |> RecentlyKnighted.transition(archer, "a_release")

    assert fired["last_event"]["type"] == "projectile_miss"
    assert fired["last_event"]["target_x"] < 25
    assert fired["last_event"]["embedded"]
    refute fired["last_event"]["settles_in_grass"]
  end

  test "missed arrows settle in the grass when nothing blocks their flight" do
    archer = member(1, "Archer")

    fired =
      RecentlyKnighted.new_state([archer])
      |> RecentlyKnighted.transition(archer, "y")
      |> RecentlyKnighted.transition(archer, "a")
      |> RecentlyKnighted.transition(archer, "a_release")

    assert fired["last_event"]["type"] == "projectile_miss"
    assert fired["last_event"]["settles_in_grass"]
    refute fired["last_event"]["embedded"]
  end

  test "normalizes diagonal stick movement and updates facing" do
    player = member(1, "Knight")
    state = RecentlyKnighted.new_state([player])
    moved = RecentlyKnighted.move(state, player, 1.0, 1.0)

    knight = moved["players"]["1"]
    assert_in_delta knight["x"] - 20, 1.7, 0.02
    assert_in_delta knight["y"] - 50, 1.7, 0.02
    assert_in_delta knight["facing_x"], 0.707, 0.001
    assert_in_delta knight["facing_y"], 0.707, 0.001
  end

  test "player collision uses the knight body rather than the health indicator" do
    moving_player = member(1, "Moving")
    nearby_player = member(2, "Nearby")

    state =
      RecentlyKnighted.new_state([moving_player, nearby_player])
      |> put_in(["players", "2", "x"], 29.0)
      |> put_in(["players", "2", "y"], 50.0)

    approached = RecentlyKnighted.move(state, moving_player, 1.0, 0.0)
    assert approached["players"]["1"]["x"] == 22.4

    blocked = RecentlyKnighted.move(approached, moving_player, 1.0, 0.0)
    assert blocked["players"]["1"]["x"] == 22.4
  end

  test "drawing a bow slows movement until the shot is released" do
    archer = member(1, "Archer")

    drawing =
      RecentlyKnighted.new_state([archer])
      |> RecentlyKnighted.transition(archer, "y")
      |> RecentlyKnighted.transition(archer, "a")

    moved = RecentlyKnighted.move(drawing, archer, 1.0, 0.0)

    assert_in_delta moved["players"]["1"]["x"] - 20, 1.32, 0.01
    assert is_binary(moved["players"]["1"]["bow_draw_started_at"])
  end

  test "sword damage is limited to one character length in the facing direction" do
    attacker = member(1, "Attacker")
    defender = member(2, "Defender")
    state = RecentlyKnighted.new_state([attacker, defender])

    in_range = put_in(state, ["players", "2", "x"], 32)
    hit = RecentlyKnighted.transition(in_range, attacker, "a")
    assert hit["players"]["2"]["health"] == 75

    out_of_range = put_in(state, ["players", "2", "x"], 33)
    miss = RecentlyKnighted.transition(out_of_range, attacker, "a")
    assert miss["players"]["2"]["health"] == 100

    behind = put_in(state, ["players", "2", "x"], 10)
    wrong_direction = RecentlyKnighted.transition(behind, attacker, "a")
    assert wrong_direction["players"]["2"]["health"] == 100
  end

  test "taking a hit interrupts a bow draw" do
    attacker = member(1, "Attacker")
    defender = member(2, "Defender")

    drawing_defender =
      RecentlyKnighted.new_state([attacker, defender])
      |> put_in(["players", "2", "x"], 32)
      |> put_in(["players", "2", "weapon"], "bow")
      |> put_in(
        ["players", "2", "bow_draw_started_at"],
        DateTime.utc_now() |> DateTime.to_iso8601()
      )

    hit = RecentlyKnighted.transition(drawing_defender, attacker, "a")

    assert hit["players"]["2"]["health"] == 75
    assert is_nil(hit["players"]["2"]["bow_draw_started_at"])
  end

  test "tracks actual team damage, kills, and deaths without counting overkill" do
    attacker = member(1, "Attacker")
    defender = member(2, "Defender")

    result =
      RecentlyKnighted.new_state([attacker, defender])
      |> put_in(["players", "2", "x"], 32)
      |> put_in(["players", "2", "health"], 20)
      |> RecentlyKnighted.transition(attacker, "a")

    assert result["team_stats"]["red"] == %{
             "kills" => 1,
             "deaths" => 0,
             "damage_given" => 20,
             "damage_taken" => 0
           }

    assert result["team_stats"]["blue"] == %{
             "kills" => 0,
             "deaths" => 1,
             "damage_given" => 0,
             "damage_taken" => 20
           }

    assert result["player_stats"]["1"] == %{
             "kills" => 1,
             "deaths" => 0,
             "damage_given" => 20,
             "damage_taken" => 0
           }

    assert result["player_stats"]["2"] == %{
             "kills" => 0,
             "deaths" => 1,
             "damage_given" => 0,
             "damage_taken" => 20
           }

    assert result["last_event"]["damage"] == 20
  end

  test "bow charge scales from one character length to two thirds of the map" do
    attacker = member(1, "Archer")
    defender = member(2, "Target")

    minimum_state =
      RecentlyKnighted.new_state([attacker, defender])
      |> put_in(["players", "2", "x"], 32)
      |> RecentlyKnighted.transition(attacker, "y")
      |> RecentlyKnighted.transition(attacker, "a")
      |> RecentlyKnighted.transition(attacker, "a_release")

    assert minimum_state["players"]["2"]["health"] == 90
    assert minimum_state["last_event"]["range"] == 12.0
    assert minimum_state["last_event"]["damage"] == 10

    fully_drawn_at =
      DateTime.utc_now()
      |> DateTime.add(-1_600, :millisecond)
      |> DateTime.to_iso8601()

    maximum_state =
      RecentlyKnighted.new_state([attacker, defender])
      |> put_in(["players", "2", "x"], 86)
      |> RecentlyKnighted.transition(attacker, "y")
      |> RecentlyKnighted.transition(attacker, "a")
      |> put_in(["players", "1", "bow_draw_started_at"], fully_drawn_at)
      |> RecentlyKnighted.transition(attacker, "a_release")

    assert maximum_state["players"]["2"]["health"] == 65
    assert maximum_state["last_event"]["range"] == 66.0
    assert maximum_state["last_event"]["damage"] == 35
    assert maximum_state["last_event"]["draw_strength"] == 1.0
  end

  test "healing reaches every living knight in radius regardless of team" do
    healer = member(1, "Healer")
    enemy = member(2, "Enemy")
    ally = member(3, "Ally")
    distant_enemy = member(4, "Distant")

    state =
      RecentlyKnighted.new_state([healer, enemy, ally, distant_enemy])
      |> put_in(["players", "1", "health"], 80)
      |> put_in(["players", "2", "x"], 30)
      |> put_in(["players", "2", "health"], 60)
      |> put_in(["players", "3", "y"], 60)
      |> put_in(["players", "3", "health"], 50)
      |> put_in(["players", "4", "x"], 60)
      |> put_in(["players", "4", "y"], 50)
      |> put_in(["players", "4", "health"], 50)

    healed = RecentlyKnighted.transition(state, healer, "x")

    assert healed["players"]["1"]["health"] == 100
    assert healed["players"]["2"]["health"] == 80
    assert healed["players"]["3"]["health"] == 70
    assert healed["players"]["4"]["health"] == 50
    targets = healed["last_event"]["targets"]
    assert [_, _, _] = targets
    assert Enum.any?(targets, &(&1["username"] == "Enemy"))
  end

  test "healing has a fifteen second cooldown" do
    healer = member(1, "Healer")

    state =
      RecentlyKnighted.new_state([healer])
      |> put_in(["players", "1", "health"], 40)

    healed = RecentlyKnighted.transition(state, healer, "x")
    assert healed["players"]["1"]["health"] == 60

    fourteen_seconds_ago =
      DateTime.utc_now()
      |> DateTime.add(-14, :second)
      |> DateTime.to_iso8601()

    cooling_down = put_in(healed, ["players", "1", "last_heal_at"], fourteen_seconds_ago)
    blocked = RecentlyKnighted.transition(cooling_down, healer, "x")
    assert blocked["players"]["1"]["health"] == 60

    fifteen_seconds_ago =
      DateTime.utc_now()
      |> DateTime.add(-15, :second)
      |> DateTime.to_iso8601()

    ready = put_in(blocked, ["players", "1", "last_heal_at"], fifteen_seconds_ago)
    healed_again = RecentlyKnighted.transition(ready, healer, "x")
    assert healed_again["players"]["1"]["health"] == 80
  end

  test "dragon lifecycle is contained in the game engine" do
    state = RecentlyKnighted.new_state([member(1, "Knight")])

    assert {:ok, state} = RecentlyKnighted.summon_dragon_state(state)
    assert state["dragon"]["health"] == 1_200
    assert {:error, :not_available} = RecentlyKnighted.summon_dragon_state(state)

    assert {:ok, state} = RecentlyKnighted.begin_dragon_attack_state(state)
    assert state["dragon"]["phase"] == "telegraph"

    assert {:ok, state} = RecentlyKnighted.resolve_dragon_attack_state(state)
    assert state["dragon"]["phase"] == "active"
    assert state["players"]["1"]["health"] == 80
    assert state["team_stats"]["red"]["damage_taken"] == 20
    assert state["player_stats"]["1"]["damage_taken"] == 20
  end

  test "the dragon remains safely on land on the river bridge map" do
    {:ok, state} =
      RecentlyKnighted.new_state([member(1, "Knight")])
      |> Map.put("map", Maps.bridge())
      |> RecentlyKnighted.summon_dragon_state()

    dragon = state["dragon"]
    assert {dragon["x"], dragon["y"]} == {50, 50}
    refute Maps.lethal_position?(state["map"], dragon["x"], dragon["y"])
  end

  test "dragon armor requires both teams and defeating it creates a shared purple victory" do
    red = member(1, "Red")
    blue = member(2, "Blue")

    {:ok, state} =
      RecentlyKnighted.new_state([red, blue])
      |> RecentlyKnighted.summon_dragon_state()

    state =
      state
      |> put_in(["dragon", "x"], 50)
      |> put_in(["dragon", "y"], 50)
      |> put_in(["players", "1", "x"], 42)
      |> put_in(["players", "1", "y"], 50)
      |> put_in(["players", "1", "facing_x"], 1.0)
      |> put_in(["players", "1", "facing_y"], 0.0)
      |> put_in(["players", "2", "x"], 58)
      |> put_in(["players", "2", "y"], 50)
      |> put_in(["players", "2", "facing_x"], -1.0)
      |> put_in(["players", "2", "facing_y"], 0.0)

    guarded = RecentlyKnighted.transition(state, red, "a")
    assert guarded["dragon"]["health"] == 1_199
    assert guarded["last_event"]["dragon_armor"] == "guarded"

    broken = RecentlyKnighted.transition(guarded, blue, "a")
    assert broken["dragon"]["health"] == 1_174
    assert broken["last_event"]["dragon_armor"] == "broken"

    winning_state =
      broken
      |> put_in(["dragon", "health"], 25)
      |> put_in(["players", "2", "last_attack_at"], nil)

    winner = RecentlyKnighted.transition(winning_state, blue, "a")

    assert winner["dragon"]["status"] == "defeated"
    assert winner["winner_team"] == "purple"
    assert winner["status"] == "winner"
  end

  test "the dragon wins only after every knight falls" do
    red = member(1, "Red")
    blue = member(2, "Blue")

    {:ok, state} =
      RecentlyKnighted.new_state([red, blue])
      |> RecentlyKnighted.summon_dragon_state()

    one_team_left = put_in(state, ["players", "2", "health"], 0)
    continuing = RecentlyKnighted.transition(one_team_left, red, "b")
    assert is_nil(continuing["winner_team"])

    wiped = put_in(continuing, ["players", "1", "health"], 0)
    defeated = RecentlyKnighted.transition(wiped, red, "b")
    assert defeated["winner_team"] == "dragon"
  end

  test "stats initialize safely for battles started before stat tracking" do
    attacker = member(1, "Attacker")
    defender = member(2, "Defender")

    result =
      RecentlyKnighted.new_state([attacker, defender])
      |> Map.delete("team_stats")
      |> Map.delete("player_stats")
      |> put_in(["players", "2", "x"], 32)
      |> RecentlyKnighted.transition(attacker, "a")

    assert result["team_stats"]["red"]["damage_given"] == 25
    assert result["team_stats"]["blue"]["damage_taken"] == 25
    assert result["player_stats"]["1"]["damage_given"] == 25
    assert result["player_stats"]["2"]["damage_taken"] == 25
  end

  test "one defeated character does not end a round while their teammate lives" do
    red_one = member(1, "Red One")
    blue_one = member(2, "Blue One")
    red_two = member(3, "Red Two")
    blue_two = member(4, "Blue Two")
    state = RecentlyKnighted.new_state([red_one, blue_one, red_two, blue_two])

    state = put_in(state, ["players", "2", "health"], 0)
    state = RecentlyKnighted.transition(state, red_one, "right")
    assert is_nil(state["winner_team"])

    state = put_in(state, ["players", "4", "health"], 0)
    state = RecentlyKnighted.transition(state, red_one, "right")
    assert state["winner_team"] == "red"
  end

  defp member(id, username) do
    %Member{
      id: id,
      user_id: id,
      username: username,
      user: %User{id: id, avatar: "owl_formal"}
    }
  end
end
