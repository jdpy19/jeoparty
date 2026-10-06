defmodule Jeoparty.Repo.Migrations.ArchivePartiesAndMembers do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :closed_at, :utc_datetime_usec
    end

    alter table(:party_members) do
      add :left_at, :utc_datetime_usec
    end

    create index(:parties, [:host_id, :closed_at])
    create index(:party_members, [:user_id, :left_at])
  end
end
