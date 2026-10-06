defmodule Jeoparty.Repo.Migrations.AddDailyDoubleWagerToGameSessions do
  use Ecto.Migration

  def change do
    alter table(:game_sessions) do
      add :daily_double_member_id, references(:party_members, on_delete: :nilify_all)
      add :daily_double_wager, :integer
    end

    create index(:game_sessions, [:daily_double_member_id])

    create constraint(:game_sessions, :daily_double_wager_must_be_non_negative,
             check: "daily_double_wager IS NULL OR daily_double_wager >= 0"
           )
  end
end
