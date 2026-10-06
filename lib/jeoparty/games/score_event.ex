defmodule Jeoparty.Games.ScoreEvent do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_score_events" do
    field :amount, :integer
    field :reason, :string
    field :metadata, :map, default: %{}
    belongs_to :session, Jeoparty.Games.Session
    belongs_to :member, Jeoparty.Parties.Member
    belongs_to :question, Jeoparty.Games.Question
    timestamps(type: :utc_datetime_usec)
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [:amount, :reason, :metadata])
    |> validate_required([:amount, :reason, :session_id, :member_id])
  end
end
