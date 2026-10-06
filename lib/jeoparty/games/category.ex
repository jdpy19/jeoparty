defmodule Jeoparty.Games.Category do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_categories" do
    field :name, :string
    field :position, :integer
    belongs_to :deck, Jeoparty.Games.Deck
    has_many :questions, Jeoparty.Games.Question
    timestamps(type: :utc_datetime)
  end

  def changeset(category, attrs) do
    category
    |> cast(attrs, [:name, :position])
    |> validate_required([:name, :position, :deck_id])
    |> validate_length(:name, min: 1, max: 80)
    |> validate_number(:position, greater_than_or_equal_to: 1, less_than_or_equal_to: 6)
    |> unique_constraint([:deck_id, :position])
  end
end
