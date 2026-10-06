defmodule Jeoparty.Repo.Migrations.RepairQuestionAttemptBuzzRound do
  use Ecto.Migration

  def up do
    execute """
    ALTER TABLE game_question_attempts
    ADD COLUMN IF NOT EXISTS buzz_round integer NOT NULL DEFAULT 1
    """

    execute """
    DROP INDEX IF EXISTS game_question_attempts_session_id_question_id_member_id_index
    """

    execute """
    CREATE UNIQUE INDEX IF NOT EXISTS game_question_attempts_buzz_round_index
    ON game_question_attempts (session_id, question_id, member_id, buzz_round)
    """
  end

  def down, do: :ok
end
