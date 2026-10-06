defmodule Jeoparty.Repo.Migrations.AddBannedAtToPartyMembers do
  use Ecto.Migration

  def change do
    alter table(:party_members) do
      add :banned_at, :utc_datetime_usec
    end

    create index(:party_members, [:party_id, :banned_at])
  end
end
