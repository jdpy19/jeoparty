defmodule Jeoparty.Repo.Migrations.CreatePartyCategoryProposals do
  use Ecto.Migration

  def change do
    create table(:party_category_proposals) do
      add :category, :string, size: 200, null: false
      add :party_id, references(:parties, on_delete: :delete_all), null: false
      add :member_id, references(:party_members, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create index(:party_category_proposals, [:party_id])
  end
end
