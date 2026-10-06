defmodule Jeoparty.Repo.Migrations.CreatePartyClicks do
  use Ecto.Migration

  def change do
    create table(:party_clicks) do
      add :clicked_at, :utc_datetime_usec, null: false
      add :party_id, references(:parties, on_delete: :delete_all), null: false
      add :member_id, references(:party_members, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime_usec)
    end

    create index(:party_clicks, [:party_id, :clicked_at])
    create index(:party_clicks, [:member_id, :clicked_at])
  end
end
