defmodule Jeoparty.Repo.Migrations.AddGameDeckToParties do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :game_deck_id, references(:game_decks, on_delete: :nilify_all)
    end

    create index(:parties, [:game_deck_id])
  end
end
