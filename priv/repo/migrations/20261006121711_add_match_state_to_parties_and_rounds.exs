defmodule Jeoparty.Repo.Migrations.AddMatchStateToPartiesAndRounds do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :match_number, :integer, null: false, default: 1
      add :match_status, :string, null: false, default: "lobby"
      add :match_wins, :map, null: false, default: %{}
    end

    alter table(:party_rounds) do
      add :match_number, :integer, null: false, default: 1
    end

    create index(:party_rounds, [:party_id, :match_number])
  end
end
