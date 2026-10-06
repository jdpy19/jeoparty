defmodule JeopartyWeb.PartyLive.Knight do
  @moduledoc "Recently Knighted actions and timer state shared by the game coordinator."

  alias Jeoparty.Games.RecentlyKnighted
  alias Jeoparty.Parties

  def joystick(party, user_id, x, y),
    do: RecentlyKnighted.joystick(party, user_id, x, y)

  def input(party, user_id, input), do: RecentlyKnighted.input(party, user_id, input)
  def summon_dragon(party, user_id), do: RecentlyKnighted.summon_dragon(party, user_id)

  def advance_dragon(party, :dragon_telegraph), do: RecentlyKnighted.begin_dragon_attack(party)
  def advance_dragon(party, :dragon_strike), do: RecentlyKnighted.resolve_dragon_attack(party)
  def finalize_round(party), do: RecentlyKnighted.finalize_round(party)

  def finalization_delay(%{
        game_mode: "recently_knighted",
        game_started: true,
        battle_state: %{"winner_team" => winner}
      })
      when is_binary(winner),
      do: 7_000

  def finalization_delay(_party), do: nil

  def timer(
        %{game_mode: "recently_knighted", battle_state: battle_state},
        true,
        false
      ) do
    dragon = get_in(battle_state, ["dragon"]) || %{}

    case {dragon["status"], dragon["phase"]} do
      {"active", "telegraph"} -> {:dragon_strike, 900}
      {"active", "active"} -> {:dragon_telegraph, 2_500}
      _ -> nil
    end
  end

  def timer(_party, _host?, _scheduled?), do: nil

  def state_payload(%{game_mode: "recently_knighted"} = party, user_id) do
    if Parties.host?(party, user_id), do: {:ok, party.battle_state}, else: :ignore
  end

  def state_payload(_party, _user_id), do: :ignore
end
