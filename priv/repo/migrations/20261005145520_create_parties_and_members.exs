defmodule Jeoparty.Repo.Migrations.CreatePartiesAndMembers do
  use Ecto.Migration

  def change do
    create table(:parties) do
      add :name, :string, null: false
      add :code, :string, null: false
      add :host_id, references(:users, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:parties, [:code])
    create index(:parties, [:host_id])

    create table(:party_members) do
      add :username, :string, null: false
      add :clicks, :integer, null: false, default: 0
      add :party_id, references(:parties, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:party_members, [:party_id, :user_id])
    create unique_index(:party_members, [:party_id, :username])
    create index(:party_members, [:user_id])
  end
end
