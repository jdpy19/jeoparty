defmodule Jeoparty.Parties.CategoryProposal do
  use Ecto.Schema
  import Ecto.Changeset

  schema "party_category_proposals" do
    field :category, :string
    field :consumed_at, :utc_datetime
    belongs_to :consumed_deck, Jeoparty.Games.Deck
    belongs_to :party, Jeoparty.Parties.Party
    belongs_to :member, Jeoparty.Parties.Member
    timestamps(type: :utc_datetime)
  end

  def changeset(proposal, attrs) do
    proposal
    |> cast(attrs, [:category])
    |> validate_required([:category])
    |> validate_length(:category, max: 200)
  end
end
