defmodule JeopartyWeb.NavigationTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias JeopartyWeb.Navigation

  test "navbar exposes public navigation to signed-out visitors" do
    document =
      render_component(&Navigation.navbar/1, id: "primary-navigation")
      |> LazyHTML.from_fragment()

    assert_element(document, "#primary-navigation nav[aria-label='Main navigation']")
    assert_element(document, "#theme-toggle[aria-label='Color theme']")
  end

  test "breadcrumbs identifies the current page" do
    document =
      render_component(&Navigation.breadcrumbs/1,
        id: "breadcrumbs",
        items: [%{label: "Parties", navigate: "/party"}, %{label: "Room"}]
      )
      |> LazyHTML.from_fragment()

    assert_element(document, "#breadcrumbs [aria-current='page']")
  end

  defp assert_element(document, selector) do
    assert document |> LazyHTML.query(selector) |> Enum.any?()
  end
end
