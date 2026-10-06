defmodule Jeoparty.Repo.Migrations.AddWinnerScoreToPartyRounds do
  use Ecto.Migration

  def change do
    alter table(:party_rounds) do
      add :winner_score, :integer, null: false, default: 1
    end
  end
end
