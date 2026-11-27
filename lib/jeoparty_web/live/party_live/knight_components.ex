defmodule JeopartyWeb.PartyLive.KnightComponents do
  @moduledoc "Recently Knighted controls and presentation."

  use JeopartyWeb, :html

  alias JeopartyWeb.Avatar
  alias JeopartyWeb.PartyLive.GameComponents

  attr :party, :any, required: true
  attr :go_timer, :any, default: nil
  attr :gamepad_inputs, :any, required: true
  attr :show_dragon_control, :boolean, default: true

  def host_controls(assigns) do
    ~H"""
    <GameComponents.host_controls
      party={@party}
      go_timer={@go_timer}
      gamepad_inputs={@gamepad_inputs}
      battle_state={@party.battle_state}
      show_dragon_control={@show_dragon_control}
    />
    """
  end

  attr :party, :map, required: true
  attr :battle_state, :map, required: true
  attr :display_only, :boolean, default: false

  def arena(assigns) do
    battle_state = assigns.battle_state || %{}

    assigns =
      assigns
      |> assign(:battle_state, battle_state)
      |> assign(:round_over?, is_binary(battle_state["winner_team"]))
      |> assign(:event_text, event_text(battle_state["last_event"]))

    ~H"""
    <section id="knight-host-arena" class="relative mt-4 w-full">
      <.active_arena battle_state={@battle_state} event_text={@event_text} />
      <.round_summary
        :if={@round_over?}
        party={@party}
        battle_state={@battle_state}
        display_only={@display_only}
      />
    </section>
    """
  end

  attr :battle_state, :map, required: true
  attr :event_text, :string, default: nil

  defp active_arena(assigns) do
    ~H"""
    <div
      id="knight-phaser-arena"
      phx-hook="RecentlyKnightedArena"
      phx-update="ignore"
      data-battle-state={Jason.encode!(@battle_state)}
      data-map-id={get_in(@battle_state, ["map", "id"])}
      class="knight-arena-shell h-[min(68vh,44rem)] min-h-80 w-full overflow-hidden rounded-[1.75rem] border-[6px] border-knight-purple bg-knight-night shadow-[0_28px_80px_rgba(38,24,79,0.42)]"
      aria-label="Recently Knighted battle arena"
    >
    </div>
    <p
      :if={@event_text}
      id="knight-host-event"
      class="knight-event-banner mx-auto -mt-5 w-fit max-w-[90%] rounded-full border-2 border-white/70 bg-knight-cream px-5 py-2 text-center text-sm font-black text-knight-purple shadow-lg"
    >
      {@event_text}
    </p>
    """
  end

  attr :party, :map, required: true
  attr :battle_state, :map, required: true
  attr :display_only, :boolean, required: true

  defp round_summary(assigns) do
    assigns =
      assigns
      |> assign(:winner_team, assigns.battle_state["winner_team"])
      |> assign(:red_stats, team_stats(assigns.battle_state, "red"))
      |> assign(:blue_stats, team_stats(assigns.battle_state, "blue"))
      |> assign(:red_players, team_players(assigns.battle_state, "red"))
      |> assign(:blue_players, team_players(assigns.battle_state, "blue"))
      |> assign(:purple_stats, combined_team_stats(assigns.battle_state))
      |> assign(:purple_players, all_players(assigns.battle_state))

    ~H"""
    <div
      id="knight-round-summary"
      class="knight-round-summary absolute inset-0 z-10 flex min-h-80 flex-col justify-center gap-6 overflow-y-auto rounded-[1.75rem] bg-knight-night p-5 text-knight-cream sm:p-8"
    >
      <header class="text-center">
        <p class="text-sm font-black uppercase tracking-[0.28em] text-knight-gold">Round complete</p>
        <h2 id="knight-host-winner" class="mt-2 text-3xl font-black sm:text-5xl">
          {winner_heading(@winner_team)}
        </h2>
        <p
          :if={@winner_team == "dragon"}
          id="knight-dragon-taunt"
          class="mx-auto mt-3 max-w-2xl text-base font-bold text-fuchsia-200 sm:text-lg"
        >
          Red and blue had one job: work together. The dragon appreciates the conveniently
          color-coded snacks.
        </p>
        <button
          :if={not @display_only}
          id="play-knight-again-button"
          type="button"
          phx-click="play_knight_again"
          class="btn mt-5 border-0 bg-knight-gold px-6 font-black text-knight-purple shadow-lg transition hover:-translate-y-0.5 hover:bg-knight-cream"
        >
          <.icon name="hero-arrow-path" class="size-5" /> Play Again
        </button>
      </header>
      <div :if={@winner_team == "purple"} class="mx-auto w-full max-w-4xl">
        <.team_stats_card
          team="purple"
          stats={@purple_stats}
          players={@purple_players}
          winner?={true}
        />
      </div>
      <div :if={@winner_team != "purple"} class="grid gap-4 sm:grid-cols-2">
        <.team_stats_card
          team="red"
          stats={@red_stats}
          players={@red_players}
          winner?={@winner_team == "red"}
        />
        <.team_stats_card
          team="blue"
          stats={@blue_stats}
          players={@blue_players}
          winner?={@winner_team == "blue"}
        />
      </div>
    </div>
    """
  end

  attr :team, :string, required: true, values: ~w(red blue purple)
  attr :stats, :map, required: true
  attr :players, :list, required: true
  attr :winner?, :boolean, required: true

  defp team_stats_card(assigns) do
    ~H"""
    <article
      id={"knight-#{@team}-stats"}
      data-team={@team}
      data-winner={to_string(@winner?)}
      data-kills={@stats["kills"]}
      data-deaths={@stats["deaths"]}
      data-damage-given={@stats["damage_given"]}
      data-damage-taken={@stats["damage_taken"]}
      class={[
        "rounded-3xl border-4 p-5 shadow-xl transition-transform",
        team_card_color(@team),
        winner_card_style(@winner?)
      ]}
    >
      <div class="flex items-center justify-between gap-3">
        <h3 class="text-2xl font-black">{String.capitalize(@team)} team</h3>
        <span
          :if={@winner?}
          class="rounded-full bg-knight-gold px-3 py-1 text-xs font-black uppercase tracking-wider text-knight-purple"
        >
          Winner
        </span>
      </div>
      <div class="mt-5 overflow-hidden rounded-2xl bg-black/25">
        <table class="w-full table-fixed text-right text-sm" aria-label={"#{@team} team round stats"}>
          <thead class="text-[0.65rem] font-black uppercase tracking-wide text-white/70">
            <tr>
              <th class="w-[42%] px-3 py-2 text-left">Player</th>
              <th class="px-1 py-2"><abbr title="Kills">K</abbr></th>
              <th class="px-1 py-2"><abbr title="Deaths">D</abbr></th>
              <th class="px-1 py-2"><abbr title="Damage given">Given</abbr></th>
              <th class="px-3 py-2"><abbr title="Damage taken">Taken</abbr></th>
            </tr>
          </thead>
          <tbody class="divide-y divide-white/10">
            <tr
              :for={player <- @players}
              id={"knight-player-#{player["member_id"]}-stats"}
              data-kills={player["stats"]["kills"]}
              data-deaths={player["stats"]["deaths"]}
              data-damage-given={player["stats"]["damage_given"]}
              data-damage-taken={player["stats"]["damage_taken"]}
            >
              <th class="px-3 py-2 text-left font-bold">
                <span class="flex min-w-0 items-center gap-2">
                  <img
                    src={Avatar.path(player["avatar"])}
                    alt=""
                    class="size-7 shrink-0 rounded-full bg-white/15 object-cover ring-1 ring-white/40"
                  />
                  <span class="truncate">{player["username"]}</span>
                </span>
              </th>
              <td class="px-1 py-2 font-mono font-black">{player["stats"]["deaths"]}</td>
              <td class="px-1 py-2 font-mono font-black">{player["stats"]["damage_given"]}</td>
              <td class="px-3 py-2 font-mono font-black">{player["stats"]["damage_taken"]}</td>
            </tr>
          </tbody>
          <tfoot
            id={"knight-#{@team}-team-totals"}
            class="border-t-2 border-white/20 bg-black/15 font-black"
          >
            <tr>
              <th class="px-3 py-2 text-left uppercase tracking-wide">Team total</th>
              <td class="px-1 py-2 font-mono">{@stats["kills"]}</td>
              <td class="px-1 py-2 font-mono">{@stats["deaths"]}</td>
              <td class="px-1 py-2 font-mono">{@stats["damage_given"]}</td>
              <td class="px-3 py-2 font-mono">{@stats["damage_taken"]}</td>
            </tr>
          </tfoot>
        </table>
      </div>
    </article>
    """
  end

  defp team_stats(battle_state, team) do
    defaults = %{"kills" => 0, "deaths" => 0, "damage_given" => 0, "damage_taken" => 0}
    Map.merge(defaults, get_in(battle_state, ["team_stats", team]) || %{})
  end

  defp team_players(battle_state, team) do
    player_stats = battle_state["player_stats"] || %{}

    battle_state
    |> Map.get("players", %{})
    |> Enum.filter(fn {_member_id, player} -> player["team"] == team end)
    |> Enum.map(fn {member_id, player} ->
      player
      |> Map.put("member_id", player["member_id"] || member_id)
      |> Map.put("stats", Map.merge(empty_stats(), player_stats[member_id] || %{}))
    end)
    |> Enum.sort_by(&String.downcase(&1["username"]))
  end

  defp all_players(battle_state) do
    team_players(battle_state, "red") ++ team_players(battle_state, "blue")
  end

  defp combined_team_stats(battle_state) do
    red = team_stats(battle_state, "red")
    blue = team_stats(battle_state, "blue")

    Map.new(empty_stats(), fn {stat, _default} ->
      {stat, red[stat] + blue[stat]}
    end)
  end

  defp empty_stats,
    do: %{"kills" => 0, "deaths" => 0, "damage_given" => 0, "damage_taken" => 0}

  defp team_card_color("red"), do: "border-red-400 bg-red-700"
  defp team_card_color("blue"), do: "border-blue-400 bg-blue-700"
  defp team_card_color("purple"), do: "border-fuchsia-300 bg-purple-700"

  defp winner_card_style(true),
    do: "scale-[1.02] border-knight-gold ring-4 ring-knight-gold/40"

  defp winner_card_style(false), do: "opacity-75"

  attr :id, :string, default: "knight-controller"

  def player_controller(assigns) do
    ~H"""
    <div id="knight-player-view" class="flex h-full min-h-0 w-full flex-col gap-3">
      <.gamepad id={@id} type={:controller} event="knight_input" full_screen={true} />
    </div>
    """
  end

  defp event_text(%{"type" => "blocked", "attacker" => attacker, "target" => target}),
    do: "#{attacker} hit #{target}'s shield"

  defp event_text(%{
         "type" => "projectile",
         "attacker" => attacker,
         "target" => target,
         "damage" => damage
       }),
       do: "#{attacker}'s arrow hit #{target} for #{damage} damage"

  defp event_text(%{
         "type" => "heal",
         "attacker" => healer,
         "targets" => targets
       })
       when is_list(targets),
       do: "#{healer}'s healing spell reached #{length(targets)} knights"

  defp event_text(%{
         "type" => "heal",
         "attacker" => healer,
         "target" => target,
         "amount" => amount
       }),
       do: "#{healer} healed #{target} for #{amount} HP"

  defp event_text(%{
         "type" => "dragon_hit",
         "attacker" => attacker,
         "damage" => damage,
         "dragon_armor" => "guarded"
       }),
       do:
         "#{attacker}'s attack barely scratched the dragon — both teams must strike! (#{damage})"

  defp event_text(%{
         "type" => "dragon_hit",
         "attacker" => attacker,
         "damage" => damage,
         "dragon_armor" => "broken"
       }),
       do: "Teamwork broke the dragon's armor! #{attacker} dealt #{damage} damage"

  defp event_text(%{"type" => "dragon_hit", "attacker" => attacker, "damage" => damage}),
    do: "#{attacker} hit the dragon for #{damage} damage"

  defp event_text(%{"type" => "dragon_strike", "target" => target, "damage" => damage}),
    do: "The dragon struck #{target} for #{damage} damage"

  defp event_text(%{"type" => "dragon_miss", "target" => target}),
    do: "#{target} dodged the dragon's attack"

  defp event_text(%{"type" => "river_fall", "target" => target}),
    do: "#{target} fell into the river"

  defp event_text(%{"type" => "projectile_miss", "attacker" => attacker, "embedded" => true}),
    do: "#{attacker}'s arrow struck the stone wall"

  defp event_text(%{"type" => "projectile_miss", "attacker" => attacker}),
    do: "#{attacker}'s arrow missed"

  defp event_text(%{"attacker" => attacker, "target" => target, "damage" => damage}),
    do: "#{attacker} hit #{target} for #{damage} damage"

  defp event_text(_event), do: nil

  defp winner_heading("purple"), do: "Purple team wins!"
  defp winner_heading("dragon"), do: "The dragon wins. Obviously."
  defp winner_heading(team), do: "#{String.capitalize(team)} team wins"
end
