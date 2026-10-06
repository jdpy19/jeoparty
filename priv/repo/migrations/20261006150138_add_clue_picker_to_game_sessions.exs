defmodule Jeoparty.Repo.Migrations.AddCluePickerToGameSessions do
  use Ecto.Migration

  def change do
    alter table(:game_sessions) do
      add :clue_picker_member_id, references(:party_members, on_delete: :nilify_all)
    end

    create index(:game_sessions, [:clue_picker_member_id])
  end
end
