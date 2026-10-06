defmodule Jeoparty.Games.Question do
  use Ecto.Schema
  import Ecto.Changeset

  @point_values [100, 200, 300, 400, 500, 600]

  schema "game_questions" do
    field :prompt, :string
    field :response, :string
    field :point_value, :integer
    field :position, :integer
    belongs_to :category, Jeoparty.Games.Category
    has_many :states, Jeoparty.Games.QuestionState
    timestamps(type: :utc_datetime)
  end

  def point_values, do: @point_values

  def changeset(question, attrs) do
    question
    |> cast(attrs, [:prompt, :response, :point_value, :position])
    |> validate_required([:prompt, :response, :point_value, :position, :category_id])
    |> validate_number(:position, greater_than_or_equal_to: 1, less_than_or_equal_to: 6)
    |> validate_inclusion(:point_value, @point_values)
    |> unique_constraint([:category_id, :position])
  end
end
