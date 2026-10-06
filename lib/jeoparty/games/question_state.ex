defmodule Jeoparty.Games.QuestionState do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_question_states" do
    field :status, :string, default: "available"
    field :selected_at, :utc_datetime_usec
    field :completed_at, :utc_datetime_usec
    belongs_to :session, Jeoparty.Games.Session
    belongs_to :question, Jeoparty.Games.Question
    timestamps(type: :utc_datetime)
  end

  def changeset(state, attrs) do
    state
    |> cast(attrs, [:status, :selected_at, :completed_at])
    |> validate_required([:status, :session_id, :question_id])
    |> validate_inclusion(:status, ~w(available active complete))
  end
end
