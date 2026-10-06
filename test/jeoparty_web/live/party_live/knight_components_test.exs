defmodule JeopartyWeb.PartyLive.KnightComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias JeopartyWeb.PartyLive.KnightComponents

  test "round summary displays both teams and highlights the winner" do
    battle_state = %{
      "winner_team" => "red",
      "team_stats" => %{
        "red" => %{"kills" => 3, "deaths" => 1, "damage_given" => 175, "damage_taken" => 80},
        "blue" => %{"kills" => 1, "deaths" => 3, "damage_given" => 80, "damage_taken" => 175}
      }
    }

    document =
      render_component(&KnightComponents.arena/1, battle_state: battle_state)
      |> LazyHTML.from_fragment()

    assert document |> LazyHTML.query("#knight-round-summary") |> Enum.any?()

    assert document
           |> LazyHTML.query("#knight-red-stats[data-winner='true'].border-knight-gold")
           |> Enum.any?()

    assert document
           |> LazyHTML.query("#knight-red-stats[data-kills='3'][data-deaths='1']")
           |> Enum.any?()

    assert document
           |> LazyHTML.query("#knight-red-stats[data-damage-given='175'][data-damage-taken='80']")
           |> Enum.any?()

    assert document
           |> LazyHTML.query("#knight-blue-stats[data-winner='false']")
           |> Enum.any?()

    refute document |> LazyHTML.query("#knight-phaser-arena") |> Enum.any?()
  end
end
