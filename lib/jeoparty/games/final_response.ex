defmodule Jeoparty.Games.FinalResponse do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_final_responses" do
    field :wager, :integer
    field :answer, :string
    field :drawing, :map
    field :result, :string, default: "pending"
    belongs_to :session, Jeoparty.Games.Session
    belongs_to :member, Jeoparty.Parties.Member
    timestamps(type: :utc_datetime_usec)
  end

  def changeset(response, attrs) do
    response
    |> cast(attrs, [:wager, :answer, :drawing, :result])
    |> validate_required([:wager, :result, :session_id, :member_id])
    |> validate_number(:wager, greater_than_or_equal_to: 0)
    |> validate_inclusion(:result, ~w(pending correct incorrect))
    |> unique_constraint([:session_id, :member_id])
  end
end
