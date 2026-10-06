defmodule Jeoparty.Games.QuestionAttempt do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_question_attempts" do
    field :clicked_at, :utc_datetime_usec
    field :answer, :string
    field :attempt_number, :integer
    field :buzz_round, :integer, default: 1
    field :result, :string, default: "pending"
    field :resolved_at, :utc_datetime_usec
    belongs_to :session, Jeoparty.Games.Session
    belongs_to :question, Jeoparty.Games.Question
    belongs_to :member, Jeoparty.Parties.Member
    timestamps(type: :utc_datetime)
  end

  def changeset(attempt, attrs) do
    attempt
    |> cast(attrs, [:clicked_at, :answer, :attempt_number, :result, :resolved_at])
    |> validate_required([
      :clicked_at,
      :attempt_number,
      :buzz_round,
      :result,
      :session_id,
      :question_id,
      :member_id
    ])
    |> validate_inclusion(:result, ~w(pending correct incorrect dismissed))
    |> validate_number(:attempt_number, greater_than: 0)
    |> validate_number(:buzz_round, greater_than: 0)
    |> unique_constraint([:session_id, :question_id, :member_id, :buzz_round],
      name: :game_question_attempts_buzz_round_index
    )
  end
end
