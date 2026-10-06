defmodule Jeoparty.Repo.Migrations.AddFastFingerTimingToPartyClicks do
  use Ecto.Migration

  def change do
    alter table(:party_clicks) do
      add :round_number, :integer
      add :false_start, :boolean, null: false, default: false
    end

    create index(:party_clicks, [:party_id, :round_number, :false_start])
  end
end
