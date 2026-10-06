defmodule Jeoparty.Repo.Migrations.AddPlayerProfilePreferences do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :username, :string, null: false, default: "Player"
      add :button_color, :string, null: false, default: "red"
    end
  end
end
