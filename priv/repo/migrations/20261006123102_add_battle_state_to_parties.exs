defmodule Jeoparty.Repo.Migrations.AddBattleStateToParties do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add :battle_state, :map, null: false, default: %{}
    end
  end
end
