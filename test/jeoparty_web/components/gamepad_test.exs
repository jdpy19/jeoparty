defmodule JeopartyWeb.GamepadTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias JeopartyWeb.Gamepad

  test "renders only the two server-selected controller types" do
    assert_element(render_gamepad(:button), "#pad")
    assert_element(render_gamepad(:controller), "#pad-dpad-center")
    assert_element(render_gamepad(:controller), "#pad-a")
    assert_element(render_gamepad(:controller), "#pad-b")
    assert_element(render_gamepad(:controller), "#pad-x")
    assert_element(render_gamepad(:controller), "#pad-y")
    assert_element(render_gamepad(:controller), "#pad-x.col-start-1.row-start-2")
    assert_element(render_gamepad(:controller), "#pad-y.col-start-2.row-start-1")
    refute_element(render_gamepad(:controller), "#pad-select")
    refute_element(render_gamepad(:controller), "#pad-start")
  end

  defp render_gamepad(type) do
    render_component(&Gamepad.gamepad/1, type: type, id: "pad")
    |> LazyHTML.from_fragment()
  end

  defp assert_element(document, selector) do
    assert document |> LazyHTML.query(selector) |> Enum.any?()
  end

  defp refute_element(document, selector) do
    refute document |> LazyHTML.query(selector) |> Enum.any?()
  end
end
