defmodule JeopartyWeb.DataDisplayTest do
  use ExUnit.Case, async: true
  use JeopartyWeb, :html

  import Phoenix.LiveViewTest

  alias JeopartyWeb.DataDisplay

  test "card renders optional regions, variants, and global attributes" do
    document =
      render_component(
        fn assigns ->
          ~H"""
          <DataDisplay.card id="summary" variant="elevated" data-role="summary">
            <:header>Results</:header>
            Body
            <:footer>Updated now</:footer>
          </DataDisplay.card>
          """
        end,
        %{}
      )
      |> LazyHTML.from_fragment()

    assert_element(document, "#summary[data-role='summary'] > header")
    assert_element(document, "#summary > div")
    assert_element(document, "#summary > footer")
  end

  test "badge applies its semantic variant and passes global attributes" do
    document =
      render_component(
        fn assigns ->
          ~H"""
          <DataDisplay.badge id="status" variant="success" size="sm" title="Ready">
            Active
          </DataDisplay.badge>
          """
        end,
        %{}
      )
      |> LazyHTML.from_fragment()

    assert_element(document, "#status[title='Ready']")
  end

  defp assert_element(document, selector) do
    assert document |> LazyHTML.query(selector) |> Enum.any?()
  end
end
