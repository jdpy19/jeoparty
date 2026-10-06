defmodule Jeoparty.Parties.Party do
  use Ecto.Schema
  import Ecto.Changeset

  schema "parties" do
    field :name, :string
    field :code, :string
    field :game_started, :boolean, default: false
    field :started_at, :utc_datetime_usec
    field :round_number, :integer, default: 0
    field :match_number, :integer, default: 1
    field :match_status, :string, default: "lobby"
    field :match_wins, :map, default: %{}
    field :battle_state, :map, default: %{}
    field :game_mode, :string, default: "fastest_finger"
    field :click_race_target, :integer, default: 100
    field :game_queue, {:array, :string}, default: []
    field :game_armed, :boolean, default: false
    belongs_to :game_deck, Jeoparty.Games.Deck
    field :closed_at, :utc_datetime_usec
    field :history_role, :string, virtual: true
    field :history_clicks, :integer, virtual: true
    field :history_wins, :integer, virtual: true
    field :history_ended_at, :utc_datetime_usec, virtual: true
    belongs_to :host, Jeoparty.Accounts.User
    has_many :members, Jeoparty.Parties.Member
    timestamps(type: :utc_datetime)
  end

  def changeset(party, attrs) do
    party
    |> cast(attrs, [:name, :code])
    |> validate_required([:name, :code, :host_id])
    |> validate_length(:name, min: 2, max: 80)
    |> unique_constraint(:code)
  end

  def settings_changeset(party, attrs) do
    party
    |> cast(attrs, [:click_race_target])
    |> validate_required([:click_race_target])
    |> validate_number(:click_race_target, greater_than: 0, less_than_or_equal_to: 10_000)
  end
end
