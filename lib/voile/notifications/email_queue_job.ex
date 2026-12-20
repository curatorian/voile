defmodule Voile.Notifications.EmailQueueJob do
  @moduledoc """
  A persisted email job for the `Voile.Notifications.EmailQueue`.

  The queue survives restarts: jobs live in the `lib_email_queue` table and
  reference an email action by `{module, function, args}` (JSON-encoded) —
  never a closure. The args must be JSON-serializable primitives (IDs,
  strings, integers); the target function is responsible for re-materializing
  records from those IDs at send time.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "lib_email_queue" do
    field :module, :string
    field :function, :string
    field :args_json, :string
    field :priority, :string, default: "normal"
    field :status, :string, default: "queued"
    field :attempts, :integer, default: 0
    field :max_attempts, :integer, default: 3
    field :metadata, :map, default: %{}
    field :last_error, :string
    field :enqueued_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @valid_priorities ~w(high normal low)

  def changeset(job, attrs) do
    job
    |> cast(attrs, [
      :module,
      :function,
      :args_json,
      :priority,
      :status,
      :attempts,
      :max_attempts,
      :metadata,
      :last_error,
      :enqueued_at
    ])
    |> validate_required([:module, :function, :args_json, :enqueued_at])
    |> validate_inclusion(:priority, @valid_priorities)
    |> validate_inclusion(:status, ~w(queued processing failed))
    |> validate_number(:attempts, greater_than_or_equal_to: 0)
    |> validate_number(:max_attempts, greater_than_or_equal_to: 0)
  end

  def valid_priority?(priority), do: priority in @valid_priorities
end
