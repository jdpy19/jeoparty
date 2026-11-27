defmodule Jeoparty.Parties.CategoryProposal do
  use Ecto.Schema
  import Ecto.Changeset

  schema "party_category_proposals" do
    field :category, :string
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
