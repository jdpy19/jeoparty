defmodule Jeoparty.Games.Session do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_sessions" do
    field :status, :string, default: "lobby"
    field :phase, :string, default: "board"
    field :round_number, :integer, default: 0
    field :daily_double_wager, :integer
    belongs_to :party, Jeoparty.Parties.Party
    belongs_to :deck, Jeoparty.Games.Deck
    belongs_to :current_question, Jeoparty.Games.Question
    belongs_to :daily_double_member, Jeoparty.Parties.Member
    belongs_to :clue_picker_member, Jeoparty.Parties.Member
    has_many :question_states, Jeoparty.Games.QuestionState
    has_many :attempts, Jeoparty.Games.QuestionAttempt
    has_many :score_events, Jeoparty.Games.ScoreEvent
    has_many :final_responses, Jeoparty.Games.FinalResponse
    timestamps(type: :utc_datetime)
  end

  def changeset(session, attrs) do
    session
    |> cast(attrs, [
      :status,
      :phase,
      :current_question_id,
      :daily_double_member_id,
      :clue_picker_member_id,
      :daily_double_wager
    ])
    |> validate_required([:status, :phase, :party_id, :deck_id])
    |> validate_inclusion(:status, ~w(lobby active complete))
    |> validate_inclusion(
      :phase,
      ~w(board daily_double clue answer_revealed final_jeopardy final_results final_winner)
    )
    |> validate_number(:daily_double_wager, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:daily_double_member_id)
    |> foreign_key_constraint(:clue_picker_member_id)
    |> check_constraint(:daily_double_wager,
      name: :daily_double_wager_must_be_non_negative
    )
  end
end
