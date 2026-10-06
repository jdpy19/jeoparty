defmodule JeopartyWeb.PartyLive.TestModeComponents do
  @moduledoc "Test Mode player experience."

  use JeopartyWeb, :html

  alias JeopartyWeb.PartyLive.GameComponents

  attr :state, :atom, required: true
  attr :party, :map, required: true
  attr :member, :map, required: true
  attr :gamepad_type, :atom, required: true
  attr :button_class, :string, required: true

  def player(%{state: :holding} = assigns) do
    ~H"""
    <GameComponents.player_holding delayed_start={false} />
    """
  end

  def player(%{state: :active} = assigns) do
    ~H"""
    <GameComponents.active_click_stage
      member={@member}
      game_mode={@party.game_mode}
      gamepad_type={@gamepad_type}
      event="gamepad_input"
      button_class={@button_class}
    />
    """
  end

  def player(assigns) do
    ~H"""
    <GameComponents.lobby_clicker member={@member} button_class={@button_class} />
    """
  end
end
