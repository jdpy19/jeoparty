defmodule Jeoparty.Games.RecentlyKnighted do
  @moduledoc """
  Game context and rules engine for Recently Knighted.

  This module owns authorization for game actions, persistence of battle state,
  arena movement, collision, combat, healing, weapons, victory detection,
  battle broadcasts, and dragon behavior. Party lifecycle code only provides
  the shared round-finalization boundary.
  """

  import Ecto.Query

  alias Jeoparty.Games.RecentlyKnighted.Maps
  alias Jeoparty.Parties
  alias Jeoparty.Parties.{Member, Party}
  alias Jeoparty.Repo

  @player_body_collision_distance 6.0
  @sword_range 12
  @bow_min_range @sword_range
  @bow_max_range 66
  @bow_min_damage 10
  @bow_max_damage 35
  @bow_full_draw_ms 1_500
  @bow_draw_deadzone_ms 80
  @bow_draw_move_multiplier 0.55
  @heal_radius 25
  @heal_amount 20
  @heal_cooldown_ms 15_000
  @dragon_health 1_200
  @dragon_guarded_damage 1
  @dragon_teamwork_window_ms 4_000
  @dragon_armor_break_ms 6_000
  @joystick_step 2.4
  @direction_step 3
  @position_min 8.0
  @position_max 92.0

  @inputs ~w(up down left right a a_release a_cancel b b_release x y)

  def input(%Party{} = party, user_id, input) when input in @inputs do
    with true <- party.game_mode == "recently_knighted" and party.game_started,
         %Member{} = member <- active_member(party.id, user_id) do
      party = Repo.get!(Party, party.id)
      state = battle_state(party)

      if state["winner_team"] do
        {:error, :round_over}
      else
        state
        |> transition(member, input)
        |> persist_state(party)
      end
    else
      _ -> {:error, :not_available}
    end
  end

  def input(%Party{}, _user_id, _input), do: {:error, :invalid_input}

  def joystick(%Party{} = party, user_id, x_axis, y_axis)
      when is_number(x_axis) and is_number(y_axis) and x_axis >= -1 and x_axis <= 1 and
             y_axis >= -1 and y_axis <= 1 do
    with true <- party.game_mode == "recently_knighted" and party.game_started,
         %Member{} = member <- active_member(party.id, user_id) do
      party = Repo.get!(Party, party.id)
      move_active_player(party, member, x_axis, y_axis)
    else
      _ -> {:error, :not_available}
    end
  end

  def joystick(%Party{}, _user_id, _x_axis, _y_axis), do: {:error, :invalid_input}

  def summon_dragon(%Party{} = party, host_user_id) do
    party = Repo.get!(Party, party.id)

    with true <-
           party.host_id == host_user_id and party.game_mode == "recently_knighted" and
             party.game_started,
         {:ok, state} <- summon_dragon_state(battle_state(party)) do
      persist_state(state, party)
    else
      _ -> {:error, :not_available}
    end
  end

  def begin_dragon_attack(%Party{} = party) do
    party = Repo.get!(Party, party.id)

    with {:ok, state} <- begin_dragon_attack_state(battle_state(party)) do
      persist_state(state, party)
    end
  end

  def resolve_dragon_attack(%Party{} = party) do
    party = Repo.get!(Party, party.id)

    with {:ok, state} <- resolve_dragon_attack_state(battle_state(party)) do
      persist_state(state, party)
    end
  end

  def finalize_round(%Party{} = party) do
    party = Repo.get!(Party, party.id)

    if party.game_mode == "recently_knighted" and party.game_started and
         winner?(battle_state(party)) do
      Parties.finalize_round(party)
    else
      {:error, :round_not_in_progress}
    end
  end

  def new_state(members) do
    build_state(members, %{"id" => "open_field", "name" => "Open Field", "obstacles" => []})
  end

  def new_state(members, round_number, seed) do
    build_state(members, Maps.for_round(round_number, seed))
  end

  defp build_state(members, map) do
    players =
      members
      |> Enum.with_index()
      |> Map.new(fn {member, index} ->
        {to_string(member.id), player_state(member, index)}
      end)

    %{
      "players" => players,
      "player_stats" =>
        Map.new(players, fn {member_id, _player} -> {member_id, empty_stats()} end),
      "map" => map,
      "status" => "active",
      "winner_team" => nil,
      "team_stats" => %{"red" => empty_stats(), "blue" => empty_stats()}
    }
  end

  def transition(state, member, input) when input in @inputs do
    player_key = to_string(member.id)
    player = get_in(state, ["players", player_key]) || player_state(member, 0)

    state
    |> apply_input(player_key, player, input)
    |> complete_if_won()
  end

  def move(state, member, x_axis, y_axis)
      when is_number(x_axis) and is_number(y_axis) and x_axis >= -1 and x_axis <= 1 and
             y_axis >= -1 and y_axis <= 1 do
    player_key = to_string(member.id)
    player = get_in(state, ["players", player_key]) || player_state(member, 0)
    magnitude = :math.sqrt(x_axis * x_axis + y_axis * y_axis)

    if magnitude < 0.18 do
      state
    else
      direction_scale = min(1.0 / magnitude, 1.0)

      movement_step = movement_step(@joystick_step, player)

      proposed_x =
        clamp_position(player["x"] + x_axis * direction_scale * movement_step)

      proposed_y =
        clamp_position(player["y"] + y_axis * direction_scale * movement_step)

      state
      |> move_player(
        player_key,
        player,
        proposed_x,
        proposed_y,
        Float.round(x_axis / magnitude, 3),
        Float.round(y_axis / magnitude, 3),
        "move"
      )
      |> complete_if_won()
    end
  end

  def summon_dragon_state(state) do
    if is_nil(get_in(state, ["dragon", "status"])) do
      {dragon_x, dragon_y} = dragon_spawn(state["map"])

      {:ok,
       Map.put(state, "dragon", %{
         "status" => "active",
         "phase" => "active",
         "health" => @dragon_health,
         "max_health" => @dragon_health,
         "team_hits" => %{},
         "armor_broken_until" => nil,
         "x" => dragon_x,
         "y" => dragon_y
       })}
    else
      {:error, :not_available}
    end
  end

  def begin_dragon_attack_state(state) do
    dragon = state["dragon"]

    with %{"status" => "active", "phase" => phase} <- dragon,
         true <- phase in [nil, "active"],
         {target_key, target} <- dragon_target_player(state) do
      dragon =
        Map.merge(dragon, %{
          "phase" => "telegraph",
          "target_key" => target_key,
          "target_x" => target["x"],
          "target_y" => target["y"]
        })

      {:ok, Map.put(state, "dragon", dragon)}
    else
      _ -> {:error, :not_available}
    end
  end

  def resolve_dragon_attack_state(state) do
    dragon = state["dragon"]

    with %{"status" => "active", "phase" => "telegraph", "target_key" => target_key} <- dragon,
         target when is_map(target) <- get_in(state, ["players", target_key]) do
      distance_from_warning =
        distance(target, %{"x" => dragon["target_x"], "y" => dragon["target_y"]})

      blocked? = target["blocking"]
      missed? = distance_from_warning > 12
      damage = if blocked? or missed?, do: 0, else: min(20, target["health"])

      updated_target =
        target
        |> cancel_bow_draw()
        |> Map.merge(%{
          "health" => max(target["health"] - damage, 0),
          "last_action" => dragon_attack_action(blocked?, missed?)
        })

      event_type = if missed?, do: "dragon_miss", else: "dragon_strike"

      updated_state =
        state
        |> put_in(["players", target_key], updated_target)
        |> record_dragon_damage(target, damage)
        |> put_in(["dragon", "phase"], "active")
        |> put_in(["dragon", "target_key"], nil)
        |> put_in(["last_event"], %{
          "id" => System.unique_integer([:positive]),
          "type" => event_type,
          "target" => target["username"],
          "damage" => damage,
          "target_x" => target["x"],
          "target_y" => target["y"]
        })
        |> complete_if_won()

      {:ok, updated_state}
    else
      _ -> {:error, :not_available}
    end
  end

  def winning_member_id(state) do
    winner_team = state["winner_team"]

    state
    |> get_in(["players"])
    |> Enum.find(fn {_member_id, player} ->
      player["team"] == winner_team and player["health"] > 0
    end)
    |> case do
      nil -> nil
      {member_id, _player} -> String.to_integer(member_id)
    end
  end

  def winner?(state), do: is_binary(state["winner_team"])

  defp battle_state(%Party{battle_state: state}), do: state || %{}

  defp move_active_player(party, member, x_axis, y_axis) do
    state = battle_state(party)

    if state["winner_team"] do
      {:error, :round_over}
    else
      state
      |> move(member, x_axis, y_axis)
      |> persist_movement(state, party)
    end
  end

  defp persist_movement(state, state, party), do: {:ok, party}

  defp persist_movement(updated_state, _previous_state, party),
    do: persist_state(updated_state, party)

  defp active_member(party_id, user_id) do
    from(member in Member,
      where:
        member.party_id == ^party_id and member.user_id == ^user_id and
          is_nil(member.left_at)
    )
    |> Repo.one()
  end

  defp persist_state(updated_state, party) do
    result =
      party
      |> Ecto.Changeset.change(battle_state: updated_state)
      |> Repo.update()

    case result do
      {:ok, updated_party} = result ->
        Parties.broadcast(updated_party, :knight_changed)
        result

      error ->
        error
    end
  end

  defp apply_input(state, player_key, _player, "a"), do: begin_attack(state, player_key)
  defp apply_input(state, player_key, _player, "a_release"), do: release_attack(state, player_key)

  defp apply_input(state, player_key, player, "a_cancel"),
    do: put_in(state, ["players", player_key], cancel_bow_draw(player))

  defp apply_input(state, player_key, _player, "x"), do: heal(state, player_key)

  defp apply_input(state, player_key, _player, direction)
       when direction in ~w(up down left right),
       do: move_in_direction(state, player_key, direction)

  defp apply_input(state, player_key, player, input),
    do: put_in(state, ["players", player_key], update_player(player, input))

  defp player_state(member, index) do
    team_slot = div(index, 2)

    %{
      "member_id" => member.id,
      "user_id" => member.user_id,
      "username" => member.username,
      "avatar" => member.user.avatar,
      "team" => if(rem(index, 2) == 0, do: "red", else: "blue"),
      "x" => if(rem(index, 2) == 0, do: 20, else: 80),
      "y" => spawn_y(team_slot),
      "facing_x" => if(rem(index, 2) == 0, do: 1.0, else: -1.0),
      "facing_y" => 0.0,
      "health" => 100,
      "weapon" => "sword",
      "blocking" => false,
      "bow_draw_started_at" => nil,
      "last_action" => nil,
      "last_attack_at" => nil,
      "last_heal_at" => nil
    }
  end

  defp spawn_y(0), do: 50
  defp spawn_y(1), do: 32
  defp spawn_y(2), do: 68
  defp spawn_y(3), do: 18
  defp spawn_y(4), do: 82
  defp spawn_y(slot), do: 12 + rem(slot, 6) * 15

  defp move_in_direction(state, player_key, input) do
    player = state["players"][player_key]
    {x, y} = {player["x"], player["y"]}
    direction_step = movement_step(@direction_step, player)

    {x, y} =
      case input do
        "up" -> {x, max(y - direction_step, @position_min)}
        "down" -> {x, min(y + direction_step, @position_max)}
        "left" -> {max(x - direction_step, @position_min), y}
        "right" -> {min(x + direction_step, @position_max), y}
      end

    {facing_x, facing_y} = direction_vector(input)

    move_player(state, player_key, player, x, y, facing_x, facing_y, input)
  end

  defp move_player(state, player_key, player, proposed_x, proposed_y, facing_x, facing_y, action) do
    if player["health"] > 0 and
         Maps.lethal_position?(state["map"], proposed_x, proposed_y) do
      fall_into_river(state, player_key, player, proposed_x, proposed_y, facing_x, facing_y)
    else
      {x, y} = collision_safe_position(state, player_key, player, proposed_x, proposed_y)

      put_in(state, ["players", player_key], %{
        player
        | "x" => Float.round(x * 1.0, 2),
          "y" => Float.round(y * 1.0, 2),
          "facing_x" => facing_x,
          "facing_y" => facing_y,
          "last_action" => action
      })
    end
  end

  defp fall_into_river(state, player_key, player, x, y, facing_x, facing_y) do
    fallen_player =
      player
      |> cancel_bow_draw()
      |> Map.merge(%{
        "x" => Float.round(x * 1.0, 2),
        "y" => Float.round(y * 1.0, 2),
        "facing_x" => facing_x,
        "facing_y" => facing_y,
        "health" => 0,
        "blocking" => false,
        "last_action" => "river_fall"
      })

    state
    |> put_in(["players", player_key], fallen_player)
    |> increment_player_stat(player["member_id"], "deaths", 1)
    |> increment_team_stat(player["team"], "deaths", 1)
    |> put_in(["last_event"], %{
      "id" => System.unique_integer([:positive]),
      "type" => "river_fall",
      "target" => player["username"],
      "damage" => player["health"],
      "target_x" => x,
      "target_y" => y
    })
  end

  defp direction_vector("up"), do: {0.0, -1.0}
  defp direction_vector("down"), do: {0.0, 1.0}
  defp direction_vector("left"), do: {-1.0, 0.0}
  defp direction_vector("right"), do: {1.0, 0.0}

  defp update_player(player, "b"),
    do:
      player
      |> cancel_bow_draw()
      |> Map.merge(%{"blocking" => true, "last_action" => "block"})

  defp update_player(player, "b_release"),
    do: %{player | "blocking" => false, "last_action" => nil}

  defp update_player(player, "y") do
    weapon = if player["weapon"] == "sword", do: "bow", else: "sword"

    player
    |> cancel_bow_draw()
    |> Map.merge(%{
      "weapon" => weapon,
      "blocking" => false,
      "last_action" => "switch_weapon"
    })
  end

  defp cancel_bow_draw(player), do: Map.put(player, "bow_draw_started_at", nil)

  defp movement_step(step, %{"bow_draw_started_at" => started_at})
       when is_binary(started_at),
       do: step * @bow_draw_move_multiplier

  defp movement_step(step, _player), do: step

  defp clamp_position(position), do: max(@position_min, min(position, @position_max))

  defp collision_safe_position(state, player_key, player, proposed_x, proposed_y) do
    cond do
      position_available?(state, player_key, proposed_x, proposed_y) ->
        {proposed_x, proposed_y}

      position_available?(state, player_key, proposed_x, player["y"]) ->
        {proposed_x, player["y"]}

      position_available?(state, player_key, player["x"], proposed_y) ->
        {player["x"], proposed_y}

      true ->
        {player["x"], player["y"]}
    end
  end

  defp position_available?(state, player_key, x, y) do
    not Maps.movement_blocked?(state["map"], x, y) and
      not collides_with_player?(state, player_key, x, y)
  end

  defp collides_with_player?(state, player_key, x, y) do
    Enum.any?(state["players"], fn
      {^player_key, _player} ->
        false

      {_other_key, %{"health" => health} = other} when health > 0 ->
        distance(%{"x" => x, "y" => y}, other) < @player_body_collision_distance

      _other ->
        false
    end)
  end

  defp begin_attack(state, attacker_key) do
    now = DateTime.utc_now()
    attacker = state["players"][attacker_key]

    cond do
      attacker["weapon"] == "bow" -> begin_bow_draw(state, attacker, attacker_key, now)
      attack_ready?(attacker, now) -> resolve_attack(state, attacker, attacker_key, now, nil)
      true -> state
    end
  end

  defp begin_bow_draw(state, attacker, attacker_key, now) do
    if is_nil(attacker["bow_draw_started_at"]) and attack_ready?(attacker, now) do
      put_in(
        state,
        ["players", attacker_key],
        attacker
        |> Map.put("bow_draw_started_at", DateTime.to_iso8601(now))
        |> Map.put("blocking", false)
        |> Map.put("last_action", "draw_bow")
      )
    else
      state
    end
  end

  defp release_attack(state, attacker_key) do
    attacker = state["players"][attacker_key]

    with "bow" <- attacker["weapon"],
         started_at when is_binary(started_at) <- attacker["bow_draw_started_at"],
         {:ok, started_at, _offset} <- DateTime.from_iso8601(started_at) do
      now = DateTime.utc_now()
      resolve_attack(state, attacker, attacker_key, now, bow_draw_strength(started_at, now))
    else
      _ -> state
    end
  end

  defp resolve_attack(state, attacker, attacker_key, now, draw_strength) do
    state =
      put_in(
        state,
        ["players", attacker_key],
        attacker
        |> Map.put("bow_draw_started_at", nil)
        |> Map.put("last_action", "attack")
        |> Map.put("last_attack_at", DateTime.to_iso8601(now))
      )

    damage_nearest_enemy(state, attacker_key, draw_strength, now)
  end

  defp damage_nearest_enemy(state, attacker_key, draw_strength, now) do
    attacker = state["players"][attacker_key]
    {damage, range} = attack_power(attacker["weapon"], draw_strength)

    case dragon_target(state, attacker, range) || nearest_enemy(state, attacker_key, range) do
      nil ->
        missed_attack(state, attacker, range, draw_strength)

      {:dragon, dragon} ->
        {dragon, damage, armor_broken?} = damage_dragon(dragon, attacker, damage, now)
        dragon_health = max(dragon["health"] - damage, 0)
        dragon_status = if dragon_health == 0, do: "defeated", else: "active"

        updated_state =
          state
          |> put_in(["dragon"], %{dragon | "health" => dragon_health, "status" => dragon_status})
          |> record_damage_to_dragon(attacker, damage)
          |> put_in(
            ["last_event"],
            attack_event(attacker, dragon, "dragon_hit", damage, "Dragon", range, draw_strength)
            |> Map.put("dragon_armor", if(armor_broken?, do: "broken", else: "guarded"))
          )

        if dragon_status == "defeated" do
          %{updated_state | "status" => "winner", "winner_team" => "purple"}
        else
          updated_state
        end

      {target_key, target} ->
        damage = if target["blocking"], do: div(damage, 2), else: damage
        damage = min(damage, target["health"])

        updated_target =
          target
          |> cancel_bow_draw()
          |> Map.merge(%{
            "health" => max(target["health"] - damage, 0),
            "last_action" => "hit"
          })

        state
        |> put_in(["players", target_key], updated_target)
        |> record_player_damage(attacker, target, damage)
        |> put_in(
          ["last_event"],
          attack_event(
            attacker,
            target,
            attack_event_type(attacker, target),
            damage,
            nil,
            range,
            draw_strength
          )
        )
    end
  end

  defp attack_event(
         attacker,
         target,
         type,
         damage,
         target_name,
         range,
         draw_strength
       ) do
    event = %{
      "id" => System.unique_integer([:positive]),
      "type" => type,
      "attacker" => attacker["username"],
      "target" => target_name || target["username"],
      "damage" => damage,
      "weapon" => attacker["weapon"],
      "attacker_x" => attacker["x"],
      "attacker_y" => attacker["y"],
      "target_x" => target["x"],
      "target_y" => target["y"]
    }

    if attacker["weapon"] == "bow" do
      Map.merge(event, %{
        "range" => Float.round(range * 1.0, 2),
        "draw_strength" => Float.round(draw_strength || 0.0, 3),
        "charge_level" => charge_level(draw_strength)
      })
    else
      event
    end
  end

  defp missed_attack(state, %{"weapon" => "bow"} = attacker, range, draw_strength) do
    endpoint = Maps.projectile_endpoint(state["map"], attacker, range)

    put_in(state, ["last_event"], %{
      "id" => System.unique_integer([:positive]),
      "type" => "projectile_miss",
      "attacker" => attacker["username"],
      "weapon" => "bow",
      "damage" => 0,
      "range" => Float.round(range * 1.0, 2),
      "draw_strength" => Float.round(draw_strength || 0.0, 3),
      "charge_level" => charge_level(draw_strength),
      "attacker_x" => attacker["x"],
      "attacker_y" => attacker["y"],
      "target_x" => endpoint["x"],
      "target_y" => endpoint["y"],
      "embedded" => endpoint["blocked"],
      "settles_in_grass" => not endpoint["blocked"]
    })
  end

  defp missed_attack(state, _attacker, _range, _draw_strength), do: state

  defp attack_power("bow", draw_strength) do
    strength = max(0.0, min(draw_strength || 0.0, 1.0))
    range = @bow_min_range + (@bow_max_range - @bow_min_range) * strength
    damage = round(@bow_min_damage + (@bow_max_damage - @bow_min_damage) * strength)
    {damage, range}
  end

  defp attack_power(_weapon, _draw_strength), do: {25, @sword_range}

  defp charge_level(strength) when strength >= 1.0, do: "full"
  defp charge_level(strength) when strength >= 0.5, do: "drawn"
  defp charge_level(_strength), do: "quick"

  defp bow_draw_strength(started_at, now) do
    elapsed_ms = max(DateTime.diff(now, started_at, :millisecond), 0)

    elapsed_ms
    |> Kernel.-(@bow_draw_deadzone_ms)
    |> max(0)
    |> Kernel./(@bow_full_draw_ms - @bow_draw_deadzone_ms)
    |> min(1.0)
  end

  defp dragon_target(state, attacker, range) do
    case state["dragon"] do
      %{"status" => "active", "health" => health} = dragon when health > 0 ->
        if distance(attacker, dragon) <= range and target_in_attack_arc?(attacker, dragon) and
             Maps.clear_attack_path?(state["map"], attacker, dragon, attacker["weapon"]),
           do: {:dragon, dragon}

      _ ->
        nil
    end
  end

  defp heal(state, healer_key) do
    now = DateTime.utc_now()
    healer = state["players"][healer_key]

    if heal_ready?(healer, now) do
      {players, targets} = heal_players_in_radius(state["players"], healer)

      players =
        Map.update!(players, healer_key, fn player ->
          player
          |> cancel_bow_draw()
          |> Map.merge(%{
            "last_action" => "heal",
            "last_heal_at" => DateTime.to_iso8601(now),
            "blocking" => false
          })
        end)

      state
      |> Map.put("players", players)
      |> put_in(["last_event"], %{
        "id" => System.unique_integer([:positive]),
        "type" => "heal",
        "attacker" => healer["username"],
        "target" => "nearby knights",
        "targets" => Enum.reverse(targets),
        "amount" => @heal_amount,
        "radius" => @heal_radius,
        "target_x" => healer["x"],
        "target_y" => healer["y"]
      })
    else
      state
    end
  end

  defp heal_players_in_radius(players, healer) do
    players
    |> Enum.map_reduce([], fn {key, player}, targets ->
      if player["health"] > 0 and distance(healer, player) <= @heal_radius do
        amount = min(@heal_amount, 100 - player["health"])
        healed_player = Map.put(player, "health", player["health"] + amount)

        target = %{
          "username" => player["username"],
          "amount" => amount,
          "x" => player["x"],
          "y" => player["y"]
        }

        {{key, healed_player}, [target | targets]}
      else
        {{key, player}, targets}
      end
    end)
    |> then(fn {player_entries, targets} -> {Map.new(player_entries), targets} end)
  end

  defp heal_ready?(%{"last_heal_at" => nil}, _now), do: true

  defp heal_ready?(%{"last_heal_at" => timestamp}, now) do
    case DateTime.from_iso8601(timestamp) do
      {:ok, last_heal_at, _offset} ->
        DateTime.diff(now, last_heal_at, :millisecond) >= @heal_cooldown_ms

      _ ->
        true
    end
  end

  defp attack_ready?(%{"last_attack_at" => nil}, _now), do: true

  defp attack_ready?(%{"last_attack_at" => timestamp}, now) do
    case DateTime.from_iso8601(timestamp) do
      {:ok, last_attack_at, _offset} -> DateTime.diff(now, last_attack_at, :millisecond) >= 500
      _ -> true
    end
  end

  defp attack_event_type(_attacker, %{"blocking" => true}), do: "blocked"
  defp attack_event_type(%{"weapon" => "bow"}, _target), do: "projectile"
  defp attack_event_type(_attacker, _target), do: "hit"

  defp nearest_enemy(state, attacker_key, range) do
    attacker = state["players"][attacker_key]

    state["players"]
    |> Enum.reject(fn {key, player} ->
      key == attacker_key or player["team"] == attacker["team"] or player["health"] <= 0
    end)
    |> Enum.map(fn {key, player} -> {key, player, distance(attacker, player)} end)
    |> Enum.filter(fn {_key, player, target_distance} ->
      target_distance <= range and target_in_attack_arc?(attacker, player) and
        Maps.clear_attack_path?(state["map"], attacker, player, attacker["weapon"])
    end)
    |> Enum.min_by(fn {_key, _player, target_distance} -> target_distance end, fn -> nil end)
    |> case do
      {key, player, _distance} -> {key, player}
      nil -> nil
    end
  end

  defp dragon_target_player(state) do
    state["players"]
    |> Enum.filter(fn {_key, player} -> player["health"] > 0 end)
    |> Enum.min_by(fn {_key, player} -> player["health"] end, fn -> nil end)
  end

  defp dragon_spawn(%{"id" => "river_bridge"}), do: {50, 50}

  defp dragon_spawn(map) do
    [{50, 18}, {50, 30}, {35, 24}, {65, 24}, {50, 50}]
    |> Enum.find(fn {x, y} ->
      not Maps.lethal_position?(map, x, y) and not Maps.movement_blocked?(map, x, y)
    end)
    |> then(&(&1 || {50, 50}))
  end

  defp damage_dragon(dragon, attacker, damage, now) do
    team = attacker["team"]
    other_team = if team == "red", do: "blue", else: "red"
    team_hits = Map.put(dragon["team_hits"] || %{}, team, DateTime.to_iso8601(now))
    armor_already_broken? = timestamp_in_future?(dragon["armor_broken_until"], now)

    partner_hit_recently? =
      timestamp_recent?(team_hits[other_team], now, @dragon_teamwork_window_ms)

    armor_broken? = armor_already_broken? or partner_hit_recently?

    armor_broken_until =
      if partner_hit_recently? do
        now
        |> DateTime.add(@dragon_armor_break_ms, :millisecond)
        |> DateTime.to_iso8601()
      else
        dragon["armor_broken_until"]
      end

    dragon =
      dragon
      |> Map.put("team_hits", team_hits)
      |> Map.put("armor_broken_until", armor_broken_until)

    {dragon, if(armor_broken?, do: damage, else: @dragon_guarded_damage), armor_broken?}
  end

  defp timestamp_recent?(nil, _now, _window_ms), do: false

  defp timestamp_recent?(timestamp, now, window_ms) do
    case DateTime.from_iso8601(timestamp) do
      {:ok, recorded_at, _offset} ->
        elapsed = DateTime.diff(now, recorded_at, :millisecond)
        elapsed >= 0 and elapsed <= window_ms

      _ ->
        false
    end
  end

  defp timestamp_in_future?(nil, _now), do: false

  defp timestamp_in_future?(timestamp, now) do
    case DateTime.from_iso8601(timestamp) do
      {:ok, expires_at, _offset} -> DateTime.compare(expires_at, now) == :gt
      _ -> false
    end
  end

  defp dragon_attack_action(true, _missed), do: "blocked_dragon_attack"
  defp dragon_attack_action(_blocked, true), do: "dodged_dragon_attack"
  defp dragon_attack_action(_blocked, _missed), do: "dragon_attack"

  defp target_in_attack_arc?(attacker, target) do
    x_distance = target["x"] - attacker["x"]
    y_distance = target["y"] - attacker["y"]
    target_distance = :math.sqrt(x_distance * x_distance + y_distance * y_distance)

    if target_distance == 0 do
      true
    else
      dot_product =
        attacker["facing_x"] * (x_distance / target_distance) +
          attacker["facing_y"] * (y_distance / target_distance)

      minimum_dot = if attacker["weapon"] == "bow", do: 0.72, else: 0.25
      dot_product >= minimum_dot
    end
  end

  defp distance(first, second) do
    :math.sqrt(:math.pow(first["x"] - second["x"], 2) + :math.pow(first["y"] - second["y"], 2))
  end

  defp empty_stats do
    %{"kills" => 0, "deaths" => 0, "damage_given" => 0, "damage_taken" => 0}
  end

  defp record_player_damage(state, attacker, target, damage) do
    state
    |> increment_player_stat(attacker["member_id"], "damage_given", damage)
    |> increment_player_stat(target["member_id"], "damage_taken", damage)
    |> increment_team_stat(attacker["team"], "damage_given", damage)
    |> increment_team_stat(target["team"], "damage_taken", damage)
    |> record_elimination(attacker, target, damage)
  end

  defp record_dragon_damage(state, target, damage) do
    state
    |> increment_player_stat(target["member_id"], "damage_taken", damage)
    |> increment_team_stat(target["team"], "damage_taken", damage)
    |> record_elimination(nil, target, damage)
  end

  defp record_damage_to_dragon(state, attacker, damage) do
    state
    |> increment_player_stat(attacker["member_id"], "damage_given", damage)
    |> increment_team_stat(attacker["team"], "damage_given", damage)
  end

  defp record_elimination(state, attacker, %{"health" => health} = target, damage)
       when damage > 0 and damage >= health do
    state
    |> increment_player_stat(attacker && attacker["member_id"], "kills", 1)
    |> increment_player_stat(target["member_id"], "deaths", 1)
    |> increment_team_stat(attacker && attacker["team"], "kills", 1)
    |> increment_team_stat(target["team"], "deaths", 1)
  end

  defp record_elimination(state, _attacker, _target, _damage), do: state

  defp increment_player_stat(state, nil, _stat, _amount), do: state

  defp increment_player_stat(state, member_id, stat, amount) do
    member_key = to_string(member_id)

    stats =
      state
      |> get_in(["player_stats", member_key])
      |> then(&Map.merge(empty_stats(), &1 || %{}))
      |> Map.update!(stat, fn current -> current + amount end)

    player_stats = Map.put(state["player_stats"] || %{}, member_key, stats)
    Map.put(state, "player_stats", player_stats)
  end

  defp increment_team_stat(state, nil, _stat, _amount), do: state

  defp increment_team_stat(state, team, stat, amount) do
    stats =
      state
      |> get_in(["team_stats", team])
      |> then(&Map.merge(empty_stats(), &1 || %{}))
      |> Map.update!(stat, fn current -> current + amount end)

    team_stats = Map.put(state["team_stats"] || %{}, team, stats)
    Map.put(state, "team_stats", team_stats)
  end

  defp complete_if_won(state) do
    if state["winner_team"] do
      state
    else
      complete_if_one_team_remains(state)
    end
  end

  defp complete_if_one_team_remains(state) do
    teams = state["players"] |> Map.values() |> Enum.map(& &1["team"]) |> Enum.uniq()

    alive_teams =
      state["players"]
      |> Map.values()
      |> Enum.filter(&(&1["health"] > 0))
      |> Enum.map(& &1["team"])
      |> Enum.uniq()

    case {get_in(state, ["dragon", "status"]), teams, alive_teams} do
      {"active", _teams, []} ->
        %{state | "status" => "winner", "winner_team" => "dragon"}

      {"active", _teams, _surviving_teams} ->
        state

      {_dragon_status, [_first_team, _second_team | _rest], [winner_team]} ->
        %{state | "status" => "winner", "winner_team" => winner_team}

      _ ->
        state
    end
  end
end
