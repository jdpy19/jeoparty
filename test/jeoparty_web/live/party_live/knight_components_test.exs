defmodule JeopartyWeb.PartyLive.KnightComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias JeopartyWeb.PartyLive.KnightComponents

  test "round summary displays both teams and highlights the winner" do
    battle_state = %{
      "winner_team" => "red",
      "players" => %{
        "11" => %{
          "member_id" => 11,
          "username" => "Ruby",
          "avatar" => "owl",
          "team" => "red"
        },
        "12" => %{
          "member_id" => 12,
          "username" => "Azure",
          "avatar" => "fox",
          "team" => "blue"
        }
      },
      "player_stats" => %{
        "11" => %{"kills" => 3, "deaths" => 1, "damage_given" => 175, "damage_taken" => 80},
        "12" => %{"kills" => 1, "deaths" => 3, "damage_given" => 80, "damage_taken" => 175}
      },
      "team_stats" => %{
        "red" => %{"kills" => 3, "deaths" => 1, "damage_given" => 175, "damage_taken" => 80},
        "blue" => %{"kills" => 1, "deaths" => 3, "damage_given" => 80, "damage_taken" => 175}
      }
    }

    document =
      render_component(&KnightComponents.arena/1,
        party: %{game_started: true},
        battle_state: battle_state
      )
      |> LazyHTML.from_fragment()

    assert document |> LazyHTML.query("#knight-round-summary") |> Enum.any?()
    assert document |> LazyHTML.query("#play-knight-again-button") |> Enum.any?()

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

    assert document
           |> LazyHTML.query("#knight-player-11-stats[data-kills='3'][data-damage-given='175']")
           |> Enum.any?()

    assert document
           |> LazyHTML.query("#knight-red-team-totals")
           |> Enum.any?()

    assert document |> LazyHTML.query("#knight-phaser-arena") |> Enum.any?()
  end

  test "dragon defeat combines both teams into a purple victory card" do
    battle_state = battle_state("purple")

    document =
      render_component(&KnightComponents.arena/1,
        party: %{game_started: true},
        battle_state: battle_state
      )
      |> LazyHTML.from_fragment()

    assert document |> LazyHTML.query("#knight-purple-stats[data-winner='true']") |> Enum.any?()

    assert document
           |> LazyHTML.query("#knight-purple-stats[data-damage-given='255']")
           |> Enum.any?()

    assert document |> LazyHTML.query("#knight-player-11-stats") |> Enum.any?()
    assert document |> LazyHTML.query("#knight-player-12-stats") |> Enum.any?()
    refute document |> LazyHTML.query("#knight-red-stats") |> Enum.any?()
  end

  test "dragon victory mocks the teams on the summary" do
    document =
      render_component(&KnightComponents.arena/1,
        party: %{game_started: true},
        battle_state: battle_state("dragon")
      )
      |> LazyHTML.from_fragment()

    assert document |> LazyHTML.query("#knight-dragon-taunt") |> Enum.any?()
    assert document |> LazyHTML.query("#knight-red-stats[data-winner='false']") |> Enum.any?()
    assert document |> LazyHTML.query("#knight-blue-stats[data-winner='false']") |> Enum.any?()
  end

  defp battle_state(winner_team) do
    %{
      "winner_team" => winner_team,
      "players" => %{
        "11" => %{
          "member_id" => 11,
          "username" => "Ruby",
          "avatar" => "owl",
          "team" => "red"
        },
        "12" => %{
          "member_id" => 12,
          "username" => "Azure",
          "avatar" => "fox",
          "team" => "blue"
        }
      },
      "player_stats" => %{
        "11" => %{"kills" => 0, "deaths" => 0, "damage_given" => 175, "damage_taken" => 80},
        "12" => %{"kills" => 0, "deaths" => 0, "damage_given" => 80, "damage_taken" => 175}
      },
      "team_stats" => %{
        "red" => %{"kills" => 0, "deaths" => 0, "damage_given" => 175, "damage_taken" => 80},
        "blue" => %{"kills" => 0, "deaths" => 0, "damage_given" => 80, "damage_taken" => 175}
      }
    }
  end
end
