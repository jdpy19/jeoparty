defmodule Jeoparty.Repo.Migrations.AddRoundClicksToPartyMembers do
  use Ecto.Migration

  def change do
    alter table(:party_members) do
      add :round_clicks, :integer, null: false, default: 0
    end
  end
end
