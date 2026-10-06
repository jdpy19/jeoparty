defmodule Jeoparty.Repo.Migrations.AddGameStateToParties do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :game_started, :boolean, default: false, null: false
      add :started_at, :utc_datetime_usec
    end
  end
end
