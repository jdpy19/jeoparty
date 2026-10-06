defmodule Jeoparty.Repo.Migrations.CreatePartyRounds do
  use Ecto.Migration

  def change do
    create table(:party_rounds) do
      add :round_number, :integer, null: false
      add :game_mode, :string, null: false
      add :started_at, :utc_datetime_usec, null: false
      add :ended_at, :utc_datetime_usec
      add :winner_username, :string
      add :winner_avatar, :string
      add :winner_clicks, :integer, null: false, default: 0
      add :party_id, references(:parties, on_delete: :delete_all), null: false
      add :winner_member_id, references(:party_members, on_delete: :nilify_all)
      timestamps(type: :utc_datetime)
    end

    create unique_index(:party_rounds, [:party_id, :round_number])
    create index(:party_rounds, [:party_id, :ended_at])
  end
end
