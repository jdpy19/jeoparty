defmodule Jeoparty.Parties.Click do
  use Ecto.Schema
  import Ecto.Changeset

  schema "party_clicks" do
    field :clicked_at, :utc_datetime_usec
    field :round_number, :integer
    field :false_start, :boolean, default: false
    belongs_to :party, Jeoparty.Parties.Party
    belongs_to :member, Jeoparty.Parties.Member
    timestamps(type: :utc_datetime_usec)
  end

  def changeset(click, attrs) do
    cast(click, attrs, [:party_id, :member_id, :clicked_at, :round_number, :false_start])
  end
end
