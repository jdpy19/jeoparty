defmodule Jeoparty.Games.RecentlyKnighted.Maps do
  @moduledoc """
  Deterministic arena layouts and geometry for Recently Knighted.

  Geometry is expressed in the same 0–100 coordinate space as knight positions,
  keeping server collision and client rendering in sync.
  """

  @knight_radius 3.0

  @wall_layouts [
    [
      {36, 12, 7, 12},
      {54, 66, 14, 7},
      {62, 38, 7, 7},
      {31, 70, 10, 6}
    ],
    [
      {43, 12, 13, 7},
      {37, 66, 7, 16},
      {61, 61, 8, 18},
      {55, 39, 12, 6}
    ],
    [
      {32, 12, 8, 13},
      {46, 68, 15, 7},
      {61, 38, 7, 7},
      {64, 57, 10, 6}
    ]
  ]

  def for_round(round_number, seed \\ 0) do
    if :erlang.phash2({seed, round_number, "recently-knighted-map"}, 2) == 0 do
      bridge()
    else
      open_field(seed + round_number)
    end
  end

  def open_field(seed \\ 0) do
    walls =
      @wall_layouts
      |> Enum.at(Integer.mod(seed, length(@wall_layouts)))
      |> Enum.with_index()
      |> Enum.map(fn {{x, y, width, height}, index} ->
        %{
          "id" => "wall-#{index + 1}",
          "kind" => "stone_wall",
          "x" => x,
          "y" => y,
          "width" => width,
          "height" => height,
          "blocks_attacks" => true
        }
      end)

    %{"id" => "open_field", "name" => "Open Field", "obstacles" => walls}
  end

  def bridge do
    %{
      "id" => "river_bridge",
      "name" => "River Bridge",
      "bridge" => %{"x" => 44, "y" => 42, "width" => 12, "height" => 16},
      "obstacles" => [
        river_bank("river-north", 8, 34),
        river_bank("river-south", 58, 34)
      ]
    }
  end

  def movement_blocked?(nil, _x, _y), do: false

  def movement_blocked?(map, x, y) do
    Enum.any?(map["obstacles"] || [], fn obstacle ->
      obstacle["kind"] != "river" and inside_expanded?(obstacle, x, y, @knight_radius)
    end)
  end

  def lethal_position?(nil, _x, _y), do: false

  def lethal_position?(map, x, y) do
    Enum.any?(map["obstacles"] || [], fn obstacle ->
      obstacle["kind"] == "river" and inside_expanded?(obstacle, x, y, 0.0)
    end)
  end

  def clear_attack_path?(nil, _attacker, _target, _weapon), do: true

  def clear_attack_path?(map, attacker, target, weapon) do
    map
    |> attack_blockers(weapon)
    |> Enum.all?(fn obstacle -> is_nil(segment_entry(attacker, target, obstacle)) end)
  end

  def projectile_endpoint(nil, attacker, range) do
    attacker
    |> endpoint_at_range(range)
    |> Map.put("blocked", false)
  end

  def projectile_endpoint(map, attacker, range) do
    destination = endpoint_at_range(attacker, range)

    case nearest_blocker_entry(map, attacker, destination) do
      nil ->
        Map.put(destination, "blocked", false)

      entry ->
        safe_entry = max(entry - 0.012, 0.0)

        %{
          "x" => interpolate(attacker["x"], destination["x"], safe_entry),
          "y" => interpolate(attacker["y"], destination["y"], safe_entry),
          "blocked" => true
        }
    end
  end

  defp river_bank(id, y, height) do
    %{
      "id" => id,
      "kind" => "river",
      "x" => 44,
      "y" => y,
      "width" => 12,
      "height" => height,
      "blocks_attacks" => false
    }
  end

  defp attack_blockers(map, weapon) do
    Enum.filter(map["obstacles"] || [], fn obstacle ->
      obstacle["blocks_attacks"] or (weapon != "bow" and obstacle["kind"] == "river")
    end)
  end

  defp nearest_blocker_entry(map, attacker, destination) do
    map
    |> attack_blockers("bow")
    |> Enum.map(&segment_entry(attacker, destination, &1))
    |> Enum.reject(&is_nil/1)
    |> Enum.min(fn -> nil end)
  end

  defp segment_entry(first, second, obstacle) do
    with {x_entry, x_exit} <-
           axis_interval(
             first["x"],
             second["x"] - first["x"],
             obstacle["x"],
             obstacle["x"] + obstacle["width"]
           ),
         {y_entry, y_exit} <-
           axis_interval(
             first["y"],
             second["y"] - first["y"],
             obstacle["y"],
             obstacle["y"] + obstacle["height"]
           ) do
      entry = max(x_entry, y_entry)
      exit = min(x_exit, y_exit)

      if entry <= exit and exit >= 0.0 and entry <= 1.0, do: max(entry, 0.0)
    end
  end

  defp axis_interval(start, delta, minimum, maximum) when abs(delta) < 0.000_001 do
    if start >= minimum and start <= maximum, do: {0.0, 1.0}
  end

  defp axis_interval(start, delta, minimum, maximum) do
    first = (minimum - start) / delta
    second = (maximum - start) / delta
    {min(first, second), max(first, second)}
  end

  defp inside_expanded?(obstacle, x, y, radius) do
    x >= obstacle["x"] - radius and
      x <= obstacle["x"] + obstacle["width"] + radius and
      y >= obstacle["y"] - radius and
      y <= obstacle["y"] + obstacle["height"] + radius
  end

  defp endpoint_at_range(attacker, range) do
    %{
      "x" => clamp(attacker["x"] + attacker["facing_x"] * range),
      "y" => clamp(attacker["y"] + attacker["facing_y"] * range)
    }
  end

  defp interpolate(first, second, amount), do: Float.round(first + (second - first) * amount, 2)
  defp clamp(value), do: max(8.0, min(value, 92.0))
end
