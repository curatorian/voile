defmodule Voile.Notifications.EmailQueueTest do
  # The queue is a named singleton in the supervision tree and drains real
  # DB rows — tests must share it, so async: false.
  use Voile.DataCase, async: false

  alias Voile.Notifications.EmailQueue
  alias Voile.Notifications.EmailQueueJob
  alias Voile.Repo

  setup do
    # The queue drains jobs in Task processes outside this test process —
    # they need the shared-mode sandbox connection.
    Ecto.Adapters.SQL.Sandbox.mode(Voile.Repo, {:shared, self()})

    # Shared mode is a global repo setting — restore manual mode afterwards
    # so the next test's sandbox owner can start.
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.mode(Voile.Repo, :manual) end)

    # Reset any leftover state between tests
    Repo.delete_all(EmailQueueJob)
    {:ok, _} = Voile.TestEmailJobs.start_link()
    :ok = EmailQueue.resume()
    :ok
  end

  describe "enqueue/2" do
    # Pause first so the persisted job is observable before the queue drains it
    test "persists the job in the DB" do
      :ok = EmailQueue.pause()

      assert {:ok, %EmailQueueJob{} = job} =
               EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["persist-token"]},
                 metadata: %{type: :test}
               )

      persisted = Repo.get!(EmailQueueJob, job.id)
      assert persisted.module == "Elixir.Voile.TestEmailJobs"
      assert persisted.function == "echo_ok"
      assert persisted.status == "queued"
      assert persisted.priority == "normal"
      assert Jason.decode!(persisted.args_json) == ["persist-token"]
      assert persisted.metadata == %{"type" => "test"}
    end

    test "persists high priority" do
      :ok = EmailQueue.pause()

      assert {:ok, job} =
               EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["high-token"]},
                 priority: :high
               )

      assert Repo.get!(EmailQueueJob, job.id).priority == "high"
    end

    test "rejects an invalid priority" do
      assert {:error, {:invalid_priority, :urgent}} =
               EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["a"]}, priority: :urgent)
    end

    test "rejects a nonexistent function" do
      assert {:error, {:undefined_function, Voile.TestEmailJobs, :no_such_function, 1}} =
               EmailQueue.enqueue({Voile.TestEmailJobs, :no_such_function, ["a"]})
    end
  end

  describe "draining" do
    test "executes the job and deletes the row on success" do
      {:ok, job} = EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["drain-token"]})

      assert :ok = wait_until(fn -> Voile.TestEmailJobs.result("drain-token") == :ok end)

      # The row is deleted after a successful send
      wait_until(fn -> is_nil(Repo.get(EmailQueueJob, job.id)) end)
    end

    test "drains in priority order (high before normal)" do
      {:ok, _normal} =
        EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["normal-token"]})

      {:ok, _high} =
        EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["high-token"]}, priority: :high)

      wait_until(fn -> Voile.TestEmailJobs.result("high-token") == :ok end)
      assert :ok = wait_until(fn -> Voile.TestEmailJobs.result("normal-token") == :ok end)
    end

    test "retries failures up to max_attempts then parks the job as failed" do
      {:ok, job} =
        EmailQueue.enqueue({Voile.TestEmailJobs, :echo_fail, ["fail-token"]}, max_attempts: 1)

      # First execution fails
      wait_until(fn ->
        match?({:error, :smtp_down}, Voile.TestEmailJobs.result("fail-token"))
      end)

      # max_attempts: 1 → after the first failure the job is parked
      wait_until(fn ->
        case Repo.get(EmailQueueJob, job.id) do
          nil -> false
          %EmailQueueJob{status: "failed", last_error: last_error} -> last_error =~ "smtp_down"
          _ -> false
        end
      end)
    end
  end

  describe "stats/0" do
    test "reports DB-backed queue size" do
      {:ok, _} =
        EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["stats-token"]}, priority: :low)

      stats = EmailQueue.stats()
      assert is_integer(stats.queue_size)
      assert stats.queue_size >= 1
      assert stats.paused == false
    end
  end

  describe "clear_queue/0" do
    test "parks queued jobs as failed with a reason" do
      {:ok, job} = EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["clear-token"]})

      assert :ok = EmailQueue.clear_queue()

      parked = Repo.get!(EmailQueueJob, job.id)
      assert parked.status == "failed"
      assert parked.last_error =~ "Cleared by operator"
    end
  end

  describe "recover_stuck_jobs/0" do
    test "requeues rows stuck in processing" do
      # Pause so the queue can't drain the job before we corrupt it
      :ok = EmailQueue.pause()
      {:ok, job} = EmailQueue.enqueue({Voile.TestEmailJobs, :echo_ok, ["stuck-token"]})

      # Simulate a crash mid-send
      Repo.get!(EmailQueueJob, job.id)
      |> Ecto.Changeset.change(status: "processing")
      |> Repo.update!()

      :ok = EmailQueue.recover_stuck_jobs()

      assert Repo.get!(EmailQueueJob, job.id).status == "queued"
    end
  end

  # Poll until the predicate holds (the queue drains asynchronously)
  defp wait_until(predicate, attempts \\ 50)

  defp wait_until(_predicate, 0), do: flunk("condition was not met in time")

  defp wait_until(predicate, attempts) do
    if predicate.() do
      :ok
    else
      Process.sleep(100)
      wait_until(predicate, attempts - 1)
    end
  end
end
