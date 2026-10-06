defmodule Jeoparty.Repo.Migrations.RepairMissingGameSessionRoundNumber do
  use Ecto.Migration

  def change do
    execute(
      """
      DO $$ BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM information_schema.columns
          WHERE table_name = 'game_sessions' AND column_name = 'round_number'
        ) THEN
        ALTER TABLE game_sessions ADD COLUMN round_number integer NOT NULL DEFAULT 0;
        END IF;
      END $$;
      """,
      "SELECT 1"
    )
  end
end
