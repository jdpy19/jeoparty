defmodule Jeoparty.Repo.Migrations.AddWinnerTeamToPartyRounds do
  use Ecto.Migration

  def change do
    alter table(:party_rounds) do
      add :winner_team, :string
    end
  end
end
