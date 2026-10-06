defmodule Jeoparty.Parties.Round do
  use Ecto.Schema

  schema "party_rounds" do
    field :round_number, :integer
    field :match_number, :integer, default: 1
    field :game_mode, :string
    field :started_at, :utc_datetime_usec
    field :ended_at, :utc_datetime_usec
    field :winner_username, :string
    field :winner_avatar, :string
    field :winner_team, :string
    field :winner_clicks, :integer, default: 0
    field :winner_score, :integer, default: 1
    belongs_to :party, Jeoparty.Parties.Party
    belongs_to :winner_member, Jeoparty.Parties.Member
    timestamps(type: :utc_datetime)
  end
end
