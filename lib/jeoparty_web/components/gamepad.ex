defmodule JeopartyWeb.Gamepad do
  @moduledoc "Reusable player controls for games."

  use Phoenix.Component

  attr :type, :atom, values: [:button, :controller], default: :button
  attr :id, :string, default: "gamepad"
  attr :event, :string, default: "gamepad_input"
  attr :input, :string, default: nil
  attr :button_class, :string, default: nil
  attr :button_label, :string, default: "Click!"
  attr :feedback_target, :string, default: nil
  attr :full_screen, :boolean, default: false

  @face_buttons [
    %{input: "y", label: "Y", kind: "y", position: "col-start-2 row-start-1"},
    %{input: "x", label: "X", kind: "x", position: "col-start-1 row-start-2"},
    %{input: "a", label: "A", kind: "a", position: "col-start-3 row-start-2"},
    %{input: "b", label: "B", kind: "b", position: "col-start-2 row-start-3"}
  ]

  def gamepad(%{type: :button} = assigns), do: button_pad(assigns)

  def gamepad(%{type: :controller} = assigns) do
    assigns
    |> assign(:face_buttons, @face_buttons)
    |> controller_pad()
  end

  defp button_pad(assigns) do
    ~H"""
    <button
      id={@id}
      type="button"
      phx-click={@event}
      phx-value-input={@input}
      phx-hook="PlayerGameButton"
      data-click-event={@event}
      data-click-input={@input}
      data-feedback-target={@feedback_target}
      class={[
        "player-game-button grid aspect-square w-full touch-manipulation select-none place-items-center rounded-[2rem] text-white shadow-2xl transition duration-150 hover:scale-[1.01] active:scale-95",
        @button_class
      ]}
    >
      <span class="text-3xl font-black">{@button_label}</span>
    </button>
    """
  end

  defp controller_pad(assigns) do
    ~H"""
    <section
      id={@id}
      class={[
        "gamepad-controller w-full max-w-3xl overflow-hidden",
        @full_screen && "h-full max-w-none"
      ]}
      aria-label="Game controller"
    >
      <div class="gamepad-controller-layout grid h-full min-h-0 items-center">
        <div
          class="gamepad-dpad grid grid-cols-3 justify-self-start drop-shadow-lg"
          aria-label="Directional pad"
        >
          <span></span>
          <.controller_button id={"#{@id}-up"} event={@event} input="up" label="↑" />
          <span></span>
          <.controller_button id={"#{@id}-left"} event={@event} input="left" label="←" />
          <span
            id={"#{@id}-dpad-center"}
            phx-hook="GamepadDPad"
            phx-update="ignore"
            data-input-event={@event}
            class="gamepad-direction grid touch-none cursor-grab place-items-center bg-slate-800 text-[0.6rem] font-black text-slate-500 shadow-inner active:cursor-grabbing"
            aria-label="Drag directional pad as joystick"
          >
            ●
          </span>
          <.controller_button id={"#{@id}-right"} event={@event} input="right" label="→" />
          <span></span>
          <.controller_button id={"#{@id}-down"} event={@event} input="down" label="↓" />
          <span></span>
        </div>

        <div
          class="gamepad-actions grid grid-cols-3 grid-rows-3 justify-self-end drop-shadow-lg"
          aria-label="Action buttons"
        >
          <.controller_button
            :for={button <- @face_buttons}
            id={"#{@id}-#{button.input}"}
            event={@event}
            input={button.input}
            label={button.label}
            kind={button.kind}
            class={button.position}
          />
        </div>
      </div>
    </section>
    """
  end

  attr :id, :string, required: true
  attr :event, :string, required: true
  attr :input, :string, required: true
  attr :label, :string, required: true
  attr :kind, :string, default: "direction"
  attr :class, :string, default: nil

  def controller_button(assigns) do
    ~H"""
    <button
      id={@id}
      type="button"
      phx-hook="GamepadButton"
      data-input-event={@event}
      data-input={@input}
      class={[
        "touch-manipulation select-none transition duration-100 active:translate-y-0.5",
        controller_button_class(@kind),
        @class
      ]}
    >
      {@label}
    </button>
    """
  end

  defp controller_button_class("direction"),
    do:
      "gamepad-direction grid place-items-center bg-slate-800 text-lg font-black text-white shadow-md"

  defp controller_button_class("a"), do: face_button_class("bg-rose-500")
  defp controller_button_class("b"), do: face_button_class("bg-amber-400")
  defp controller_button_class("x"), do: face_button_class("bg-sky-500")
  defp controller_button_class("y"), do: face_button_class("bg-emerald-500")

  defp face_button_class(color) do
    "gamepad-face grid place-items-center rounded-full #{color} font-black text-white shadow-lg hover:scale-105 active:scale-95"
  end
end
