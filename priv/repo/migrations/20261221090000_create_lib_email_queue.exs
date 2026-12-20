defmodule Voile.Repo.Migrations.CreateLibEmailQueue do
  use Ecto.Migration

  def change do
    create table(:lib_email_queue, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :module, :string, null: false
      add :function, :string, null: false
      # JSON-encoded list of arguments for apply(module, function, args)
      add :args_json, :text, null: false
      add :priority, :string, null: false, default: "normal"
      add :status, :string, null: false, default: "queued"
      add :attempts, :integer, null: false, default: 0
      add :max_attempts, :integer, null: false, default: 3
      add :metadata, :map, default: %{}
      add :last_error, :text
      add :enqueued_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    # Drain order: priority first, then oldest enqueued
    create index(:lib_email_queue, [:status, :priority, :enqueued_at],
             name: :lib_email_queue_drain_idx,
             where: "status = 'queued'"
           )

    create index(:lib_email_queue, [:status], where: "status = 'processing'")
  end
end
