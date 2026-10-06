defmodule JeopartyWeb.PartyLive.PartyComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Jeoparty.Parties.Round
  alias JeopartyWeb.PartyLive.PartyComponents

  test "round history identifies the Recently Knighted winning team" do
    round = %Round{
      id: 42,
      round_number: 3,
      game_mode: "recently_knighted",
      winner_team: "red"
    }

    document =
      render_component(&PartyComponents.round_history_card/1,
        rounds: [{"party-rounds-42", round}]
      )
      |> LazyHTML.from_fragment()

    assert document
           |> LazyHTML.query("#round-winner-team-42[data-team='red'].bg-red-600")
           |> Enum.any?()
  end
end
