defmodule Jeoparty.Games.Deck do
  use Ecto.Schema
  import Ecto.Changeset

  schema "game_decks" do
    field :name, :string
    field :description, :string
    field :final_prompt, :string
    field :final_response, :string
    field :status, :string, default: "draft"
    belongs_to :host, Jeoparty.Accounts.User
    has_many :categories, Jeoparty.Games.Category
    has_many :sessions, Jeoparty.Games.Session
    timestamps(type: :utc_datetime)
  end

  def changeset(deck, attrs) do
    deck
    |> cast(attrs, [:name, :description, :final_prompt, :final_response, :status])
    |> validate_required([:name, :host_id])
    |> validate_length(:name, min: 2, max: 120)
    |> validate_inclusion(:status, ~w(draft published archived))
  end
end
