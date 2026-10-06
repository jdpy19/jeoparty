defmodule Jeoparty.Repo.Migrations.RepairFalseStartTimingSchema do
  use Ecto.Migration

  def change do
    execute("ALTER TABLE party_clicks ADD COLUMN IF NOT EXISTS round_number integer")

    execute(
      "ALTER TABLE party_clicks ADD COLUMN IF NOT EXISTS false_start boolean NOT NULL DEFAULT false"
    )

    execute(
      "CREATE INDEX IF NOT EXISTS party_clicks_party_id_round_number_false_start_index ON party_clicks (party_id, round_number, false_start)"
    )
  end
end
