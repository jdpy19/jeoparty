defmodule Jeoparty.Repo.Migrations.AddAnswerToQuestionAttempts do
  use Ecto.Migration

  def change do
    alter table(:game_question_attempts) do
      add :answer, :text
    end
  end
end
