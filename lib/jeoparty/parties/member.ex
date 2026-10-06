defmodule Jeoparty.Parties.Member do
  use Ecto.Schema
  import Ecto.Changeset

  schema "party_members" do
    field :username, :string
    field :clicks, :integer, default: 0
    field :round_clicks, :integer, default: 0
    field :score, :integer, virtual: true
    field :last_clicked_at, :utc_datetime_usec, virtual: true
    field :rank, :integer, virtual: true
    field :left_at, :utc_datetime_usec
    field :banned_at, :utc_datetime_usec
    belongs_to :party, Jeoparty.Parties.Party
    belongs_to :user, Jeoparty.Accounts.User
    timestamps(type: :utc_datetime)
  end

  def changeset(member, attrs) do
    member
    |> cast(attrs, [:username, :clicks])
    |> validate_required([:username, :party_id, :user_id])
    |> validate_length(:username, min: 2, max: 24)
    |> validate_format(:username, ~r/^[[:alnum:] _-]+$/)
    |> unique_constraint([:party_id, :user_id])
    |> unique_constraint([:party_id, :username])
  end
end
