defmodule Jeoparty.Repo.Migrations.CreateJeopardyGameTablesSchema do
  use Ecto.Migration

  def change do
    create table(:game_decks) do
      add :name, :string, null: false
      add :description, :text
      add :status, :string, null: false, default: "draft"
      add :host_id, references(:users, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create index(:game_decks, [:host_id, :status])

    create table(:game_categories) do
      add :name, :string, null: false
      add :position, :integer, null: false
      add :deck_id, references(:game_decks, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:game_categories, [:deck_id, :position])

    create table(:game_questions) do
      add :prompt, :text, null: false
      add :response, :text, null: false
      add :point_value, :integer, null: false
      add :position, :integer, null: false
      add :category_id, references(:game_categories, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:game_questions, [:category_id, :position])
    create index(:game_questions, [:category_id, :point_value])

    create table(:game_sessions) do
      add :status, :string, null: false, default: "lobby"
      add :phase, :string, null: false, default: "board"
      add :current_question_id, references(:game_questions, on_delete: :nilify_all)
      add :party_id, references(:parties, on_delete: :delete_all), null: false
      add :deck_id, references(:game_decks, on_delete: :restrict), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:game_sessions, [:party_id])

    create table(:game_question_states) do
      add :status, :string, null: false, default: "available"
      add :selected_at, :utc_datetime_usec
      add :completed_at, :utc_datetime_usec
      add :session_id, references(:game_sessions, on_delete: :delete_all), null: false
      add :question_id, references(:game_questions, on_delete: :restrict), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:game_question_states, [:session_id, :question_id])

    create table(:game_question_attempts) do
      add :clicked_at, :utc_datetime_usec, null: false
      add :attempt_number, :integer, null: false
      add :result, :string, null: false, default: "pending"
      add :resolved_at, :utc_datetime_usec
      add :session_id, references(:game_sessions, on_delete: :delete_all), null: false
      add :question_id, references(:game_questions, on_delete: :restrict), null: false
      add :member_id, references(:party_members, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:game_question_attempts, [:session_id, :question_id, :member_id])
    create index(:game_question_attempts, [:session_id, :question_id, :clicked_at])

    create table(:game_score_events) do
      add :amount, :integer, null: false
      add :reason, :string, null: false
      add :metadata, :map, null: false, default: %{}
      add :session_id, references(:game_sessions, on_delete: :delete_all), null: false
      add :member_id, references(:party_members, on_delete: :delete_all), null: false
      add :question_id, references(:game_questions, on_delete: :nilify_all)
      timestamps(type: :utc_datetime_usec)
    end

    create index(:game_score_events, [:session_id, :member_id])

    create table(:game_final_responses) do
      add :wager, :integer, null: false
      add :answer, :text
      add :drawing, :map
      add :result, :string, null: false, default: "pending"
      add :session_id, references(:game_sessions, on_delete: :delete_all), null: false
      add :member_id, references(:party_members, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:game_final_responses, [:session_id, :member_id])
  end
end
