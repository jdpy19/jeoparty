defmodule Jeoparty.Repo.Migrations.RepairMissingDailyDoubleColumns do
  use Ecto.Migration

  def change do
    execute(
      """
      DO $$ BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM information_schema.columns
          WHERE table_name = 'game_sessions' AND column_name = 'daily_double_member_id'
        ) THEN
          ALTER TABLE game_sessions
          ADD COLUMN daily_double_member_id bigint REFERENCES party_members(id) ON DELETE SET NULL;
        END IF;
      END $$;
      """,
      "SELECT 1"
    )

    execute(
      """
      DO $$ BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM information_schema.columns
          WHERE table_name = 'game_sessions' AND column_name = 'daily_double_wager'
        ) THEN
          ALTER TABLE game_sessions ADD COLUMN daily_double_wager integer;
        END IF;
      END $$;
      """,
      "SELECT 1"
    )

    execute(
      "CREATE INDEX IF NOT EXISTS game_sessions_daily_double_member_id_index ON game_sessions (daily_double_member_id)",
      "SELECT 1"
    )
  end
end
