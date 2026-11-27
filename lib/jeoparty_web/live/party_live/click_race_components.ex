defmodule JeopartyWeb.PartyLive.ClickRaceComponents do
  @moduledoc "Click Race host results and player experience."

  use JeopartyWeb, :html

  alias Jeoparty.Parties
  alias JeopartyWeb.PartyLive.GameComponents

  attr :party, :map, required: true
  attr :latest_round, :map, required: true
  attr :results, :any, required: true
  attr :display_only, :boolean, default: false

  def host_results(assigns) do
    assigns =
      assign(
        assigns,
        :final,
        GameComponents.click_race_winner?(assigns.party, assigns.latest_round)
      )

    ~H"""
    <GameComponents.click_race_results_panel
      :if={@party.game_started || @final}
      party={@party}
      results={@results}
      final={@final}
    />
    <button
      :if={@party.game_started && not @display_only}
      id="host-end-round-button"
      type="button"
      phx-click="end_round"
      class="btn btn-primary w-full sm:w-auto"
    >
      End round
    </button>
    """
  end

  attr :state, :atom, required: true
  attr :party, :map, required: true
  attr :member, :map, required: true
  attr :result, :any, default: nil
  attr :gamepad_type, :atom, required: true
  attr :button_class, :string, required: true

  def player(%{state: :countdown} = assigns) do
    ~H"""
    <GameComponents.player_countdown
      false_start={@member.round_clicks < 0}
      false_start_id="click-race-false-start"
      false_start_message={false_start_message()}
      ready_button_id="click-race-ready-button"
      button_class={@button_class}
    />
    """
  end

  def player(%{state: :holding} = assigns) do
    ~H"""
    <GameComponents.player_holding delayed_start={true} />
    """
  end

  def player(%{state: :active, result: %{finished: true}} = assigns) do
    ~H"""
    <div id="click-race-placement" class="grid h-full place-items-center px-4 text-center">
      <div class="w-full rounded-3xl border-2 border-warning/40 bg-warning/15 p-8 shadow-xl">
        <p class="text-sm font-black uppercase tracking-[0.2em] text-warning">
          {JeopartyWeb.PartyLive.GameResults.placement(@result.rank)}
        </p>
        <p class="mt-3 text-3xl font-black">You finished!</p>
        <p class="mt-3 text-sm text-base-content/60">Waiting for the host to end the round.</p>
      </div>
    </div>
    """
  end

  def player(%{state: :active} = assigns) do
    ~H"""
    <GameComponents.active_click_stage
      member={@member}
      game_mode={@party.game_mode}
      gamepad_type={@gamepad_type}
      event="click"
      button_class={@button_class}
      feedback_target="player-round-click-total"
    />
    """
  end

  def player(assigns) do
    ~H"""
    <GameComponents.lobby_clicker member={@member} button_class={@button_class} />
    """
  end

  defp false_start_message,
    do: "False start · -#{Parties.click_race_false_start_penalty()} clicks"
end
