defmodule Jeoparty.Repo.Migrations.AddRoundNumberToGameSessions do
  use Ecto.Migration

  def change do
    alter table(:game_sessions) do
      add :round_number, :integer, null: false, default: 0
    end
  end
end
