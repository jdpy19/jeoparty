defmodule Jeoparty.Repo.Migrations.AddRoundNumberToParties do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :round_number, :integer, null: false, default: 0
      add :game_mode, :string, null: false, default: "fastest_finger"
    end
  end
end
