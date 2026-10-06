defmodule JeopartyWeb.PartyLive.FastestFingerComponents do
  @moduledoc "Fastest Finger host results and player experience."

  use JeopartyWeb, :html

  alias Jeoparty.Parties
  alias JeopartyWeb.PartyLive.GameComponents

  attr :party, :map, required: true
  attr :first_click, :any, default: nil
  attr :results, :any, required: true

  def host_results(assigns) do
    ~H"""
    <GameComponents.fastest_finger_results_panel
      :if={results_visible?(@party, @first_click)}
      results={@results}
      final={not is_nil(@first_click)}
    />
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
      false_start={not is_nil(@result) and @result.false_start}
      false_start_id="player-false-start"
      false_start_message={false_start_message()}
      ready_button_id="fast-finger-ready-button"
      button_class={@button_class}
    />
    """
  end

  def player(%{state: :holding} = assigns) do
    ~H"""
    <GameComponents.player_holding delayed_start={true} />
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
    />
    """
  end

  def player(%{state: :result} = assigns) do
    ~H"""
    <GameComponents.player_click_result result={@result} />
    """
  end

  def player(assigns) do
    ~H"""
    <GameComponents.lobby_clicker member={@member} button_class={@button_class} />
    """
  end

  defp results_visible?(party, first_click),
    do: party.game_started or party.game_armed or not is_nil(first_click)

  defp false_start_message do
    penalty = GameComponents.format_penalty_ms(Parties.fast_finger_false_start_penalty_ms())
    "False start · #{penalty} penalty"
  end
end
