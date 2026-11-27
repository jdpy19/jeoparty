defmodule Jeoparty.Repo.Migrations.ConsumeCategoryProposals do
  use Ecto.Migration

  def change do
    alter table(:party_category_proposals) do
      add :consumed_at, :utc_datetime
      add :consumed_deck_id, references(:game_decks, on_delete: :nilify_all)
    end
  end
end
