defmodule JeopartyWeb.PartyLive.GameResults do
  @moduledoc "Presentation data for live game results."

  alias Jeoparty.Parties

  def lobby_leaderboard(members) do
    members
    |> Enum.sort_by(fn member ->
      {-member.score, -member.clicks, String.downcase(member.username), member.id}
    end)
    |> Enum.with_index(1)
    |> Enum.map(fn {member, rank} -> %{member | rank: rank} end)
  end

  def fastest_finger_results(party) do
    party
    |> Parties.list_fastest_finger_results()
    |> Enum.with_index(1)
    |> Enum.map(fn {result, rank} -> Map.put(result, :rank, rank) end)
  end

  def click_race_results(%{game_mode: "click_race"} = party, members) do
    round_clicks = click_race_round_clicks(party, members)
    finishers = party |> Parties.click_race_finishers() |> Enum.with_index(1) |> Map.new()

    members
    |> Enum.sort_by(fn member ->
      case Map.get(finishers, member.id) do
        nil -> {1, -Map.get(round_clicks, member.id, 0), member.id}
        place -> {0, place, member.id}
      end
    end)
    |> Enum.with_index(1)
    |> Enum.map(fn {member, rank} ->
      %{
        id: member.id,
        username: member.username,
        avatar: member.user.avatar,
        button_color: member.user.button_color,
        clicks: Map.get(round_clicks, member.id, 0),
        rank: rank,
        finished: Map.has_key?(finishers, member.id)
      }
    end)
  end

  def click_race_results(_party, _members), do: []

  defp click_race_round_clicks(%{game_started: false, game_armed: false} = party, _members),
    do: Parties.click_race_round_clicks(party, party.round_number)

  defp click_race_round_clicks(_party, members),
    do: Map.new(members, &{&1.id, &1.round_clicks})

  def placement(1), do: "Winner · 1st place"

  def placement(rank) do
    suffix =
      if rem(rank, 100) in 11..13 do
        "th"
      else
        case rem(rank, 10) do
          1 -> "st"
          2 -> "nd"
          3 -> "rd"
          _ -> "th"
        end
      end

    "#{rank}#{suffix} place"
  end
end
