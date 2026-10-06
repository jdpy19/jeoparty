defmodule JeopartyWeb.PartyLive.KnightComponents do
  @moduledoc "Recently Knighted controls and presentation."

  use JeopartyWeb, :html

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

  attr :battle_state, :map, required: true

  def arena(assigns) do
    battle_state = assigns.battle_state || %{}

    assigns =
      assigns
      |> assign(:battle_state, battle_state)
      |> assign(:round_over?, is_binary(battle_state["winner_team"]))
      |> assign(:event_text, event_text(battle_state["last_event"]))

    ~H"""
    <section id="knight-host-arena" class="mt-4 w-full">
      <.round_summary :if={@round_over?} battle_state={@battle_state} />
      <.active_arena :if={not @round_over?} battle_state={@battle_state} event_text={@event_text} />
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

  attr :battle_state, :map, required: true

  defp round_summary(assigns) do
    assigns =
      assigns
      |> assign(:winner_team, assigns.battle_state["winner_team"])
      |> assign(:red_stats, team_stats(assigns.battle_state, "red"))
      |> assign(:blue_stats, team_stats(assigns.battle_state, "blue"))

    ~H"""
    <div
      id="knight-round-summary"
      class="flex min-h-80 flex-col justify-center gap-6 rounded-[1.75rem] bg-knight-night p-5 text-knight-cream sm:p-8"
    >
      <header class="text-center">
        <p class="text-sm font-black uppercase tracking-[0.28em] text-knight-gold">Round complete</p>
        <h2 id="knight-host-winner" class="mt-2 text-3xl font-black sm:text-5xl">
          {String.capitalize(@winner_team)} team wins
        </h2>
      </header>
      <div class="grid gap-4 sm:grid-cols-2">
        <.team_stats_card
          team="red"
          stats={@red_stats}
          winner?={@winner_team == "red"}
        />
        <.team_stats_card
          team="blue"
          stats={@blue_stats}
          winner?={@winner_team == "blue"}
        />
      </div>
    </div>
    """
  end

  attr :team, :string, required: true, values: ~w(red blue)
  attr :stats, :map, required: true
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
      <dl class="mt-5 grid grid-cols-2 gap-3">
        <.stat label="Kills" value={@stats["kills"]} />
        <.stat label="Deaths" value={@stats["deaths"]} />
        <.stat label="Damage given" value={@stats["damage_given"]} />
        <.stat label="Damage taken" value={@stats["damage_taken"]} />
      </dl>
    </article>
    """
  end

  attr :label, :string, required: true
  attr :value, :integer, required: true

  defp stat(assigns) do
    ~H"""
    <div class="rounded-2xl bg-black/25 p-3 text-center">
      <dt class="text-xs font-bold uppercase tracking-wide text-white/75">{@label}</dt>
      <dd class="mt-1 text-3xl font-black">{@value}</dd>
    </div>
    """
  end

  defp team_stats(battle_state, team) do
    defaults = %{"kills" => 0, "deaths" => 0, "damage_given" => 0, "damage_taken" => 0}
    Map.merge(defaults, get_in(battle_state, ["team_stats", team]) || %{})
  end

  defp team_card_color("red"), do: "border-red-400 bg-red-700"
  defp team_card_color("blue"), do: "border-blue-400 bg-blue-700"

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

  defp event_text(%{"type" => "dragon_hit", "attacker" => attacker, "damage" => damage}),
    do: "#{attacker} hit the dragon for #{damage} damage"

  defp event_text(%{"type" => "dragon_strike", "target" => target, "damage" => damage}),
    do: "The dragon struck #{target} for #{damage} damage"

  defp event_text(%{"type" => "dragon_miss", "target" => target}),
    do: "#{target} dodged the dragon's attack"

  defp event_text(%{"type" => "projectile_miss", "attacker" => attacker}),
    do: "#{attacker}'s arrow missed"

  defp event_text(%{"attacker" => attacker, "target" => target, "damage" => damage}),
    do: "#{attacker} hit #{target} for #{damage} damage"

  defp event_text(_event), do: nil
end
