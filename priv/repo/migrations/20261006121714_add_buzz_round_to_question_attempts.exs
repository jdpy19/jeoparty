defmodule Jeoparty.Repo.Migrations.AddBuzzRoundToQuestionAttempts do
  use Ecto.Migration

  def change do
    alter table(:game_question_attempts) do
      add :buzz_round, :integer, null: false, default: 1
    end

    drop_if_exists unique_index(:game_question_attempts, [
                     :session_id,
                     :question_id,
                     :member_id
                   ])

    create unique_index(
             :game_question_attempts,
             [:session_id, :question_id, :member_id, :buzz_round],
             name: :game_question_attempts_buzz_round_index
           )
  end
end
