defmodule Jeoparty.Repo.Migrations.AddGameSettingsToParties do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :click_race_target, :integer, null: false, default: 100
      add :game_queue, {:array, :string}, null: false, default: []
      add :game_armed, :boolean, null: false, default: false
    end
  end
end
