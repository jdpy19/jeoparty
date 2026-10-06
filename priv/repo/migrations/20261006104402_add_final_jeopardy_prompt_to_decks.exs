defmodule Jeoparty.Repo.Migrations.AddFinalJeopardyPromptToDecks do
  use Ecto.Migration

  def change do
    alter table(:game_decks) do
      add :final_prompt, :text
      add :final_response, :text
    end
  end
end
