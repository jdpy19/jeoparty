defmodule Jeoparty.Repo.Migrations.AddAvatarColumnToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :avatar, :string, null: false, default: "owl"
    end
  end
end
