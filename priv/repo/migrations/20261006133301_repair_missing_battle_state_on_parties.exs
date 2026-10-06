defmodule Jeoparty.Repo.Migrations.RepairMissingBattleStateOnParties do
  use Ecto.Migration

  def change do
    alter table(:parties) do
      add_if_not_exists :battle_state, :map, null: false, default: %{}
    end
  end
end
