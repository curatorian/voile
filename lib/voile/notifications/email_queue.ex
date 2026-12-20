defmodule Voile.Notifications.EmailQueue do
  @moduledoc """
  Durable email queue: sends emails with configurable delays to avoid spam
  filters, and survives restarts — jobs are persisted in the `lib_email_queue`
  table, not GenServer memory.

  Features:
  - Persistence: queued jobs live in Postgres; a crash or deploy never loses mail
  - Rate limiting: configurable delay between emails
  - Retry logic: failed emails are retried up to N times, then parked as `failed`
  - Async sending: email functions run in a supervised Task, never blocking the GenServer
  - Statistics: in-memory counters since boot + DB-backed queue state

  Configuration:
  - config :voile, :email_queue_delay, 2000  # milliseconds between emails (default: 2 seconds)
  - config :voile, :email_queue_max_retries, 3  # maximum retry attempts (default: 3)
  - config :voile, :email_queue_max_size, 10_000  # max queued jobs before dropping (default: 10_000)

  ## Job specification

  Because jobs must survive restarts, `enqueue/2` takes a *serializable*
  specification instead of a closure:

      EmailQueue.enqueue(
        {MyMailer, :send_welcome_email, [user_id]},
        metadata: %{user_id: user_id}
      )

  `args` must be JSON-serializable primitives (IDs, strings, integers). The
  target function re-materializes records from those IDs at send time and
  returns `:ok` or `{:error, reason}`.
  """

  use GenServer
  require Logger

  import Ecto.Query, only: [from: 2]

  alias Voile.Notifications.EmailQueueJob
  alias Voile.Repo

  @default_delay 2000
  @default_max_retries 3
  @default_max_queue_size 10_000
  # 1 minute before retry
  @retry_delay 60_000
  # Timeout for the email-sending Task
  @send_timeout_ms 30_000

  # Client API

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Queue an email to be sent.

  ## Parameters
  - spec: `{module, function, args}` — the email action. `args` must be a
    JSON-serializable list (IDs, strings, integers); the target function
    re-materializes records from those IDs at send time and must return
    `:ok` or `{:error, reason}`.
  - opts:
    - :priority - :high, :normal, or :low (default: :normal)
    - :metadata - map of metadata stored with the job
    - :max_attempts - override the configured retry count

  ## Examples

      EmailQueue.enqueue(
        {LoanReminderEmail, :send_reminder_email_by_ids, [member_id, transaction_ids, 3]},
        metadata: %{member_id: member_id, type: :reminder}
      )
  """
  def enqueue({module, function, args}, opts \\ [])
      when is_atom(module) and is_atom(function) and is_list(args) do
    # Catch typos at enqueue time — a bad spec would otherwise be persisted
    # and fail on every retry attempt.
    if Code.ensure_loaded?(module) and function_exported?(module, function, length(args)) do
      priority = Keyword.get(opts, :priority, :normal)
      metadata = Keyword.get(opts, :metadata, %{})
      max_attempts = Keyword.get(opts, :max_attempts, get_max_retries())

      if EmailQueueJob.valid_priority?(to_string(priority)) do
        spec = {module, function, args, to_string(priority), metadata, max_attempts}
        GenServer.call(__MODULE__, {:enqueue, spec}, 10_000)
      else
        {:error, {:invalid_priority, priority}}
      end
    else
      {:error, {:undefined_function, module, function, length(args)}}
    end
  end

  @doc """
  Get current queue statistics (in-memory counters since boot + DB counts).
  """
  def stats do
    GenServer.call(__MODULE__, :stats)
  end

  @doc """
  Clear all queued (not yet sent) jobs. Failed jobs are kept for inspection.
  """
  def clear_queue do
    GenServer.call(__MODULE__, :clear_queue)
  end

  @doc """
  Pause email processing.
  """
  def pause do
    GenServer.call(__MODULE__, :pause)
  end

  @doc """
  Resume email processing.
  """
  def resume do
    GenServer.call(__MODULE__, :resume)
  end

  # Server Callbacks

  @impl true
  def init(_opts) do
    Logger.info("Email queue started with delay: #{get_delay()}ms (durable, DB-backed)")

    # A crash mid-send can leave rows in "processing" — requeue them.
    recover_stuck_jobs()

    state = %{
      processing: false,
      paused: false,
      current_job: nil,
      current_ref: nil,
      stats: %{
        sent: 0,
        failed: 0,
        retried: 0,
        dropped: 0
      }
    }

    state = maybe_start_processing(state)
    {:ok, state}
  end

  @impl true
  def handle_call(
        {:enqueue, {module, function, args, priority, metadata, max_attempts}},
        _from,
        state
      ) do
    # Backpressure: refuse new jobs when the queued backlog is at capacity
    if Repo.aggregate(queued_query(), :count, :id) >= get_max_queue_size() do
      Logger.warning("Email queue full (#{get_max_queue_size()} queued), dropping job")

      {:reply, {:error, :queue_full}, %{state | stats: update_stats(state.stats, :dropped, 1)}}
    else
      do_enqueue({module, function, args, priority, metadata, max_attempts}, state)
    end
  end

  @impl true
  def handle_call(:stats, _from, state) do
    queued_count = Repo.aggregate(queued_query(), :count, :id)

    stats =
      state.stats
      |> Map.put(:queue_size, queued_count)
      |> Map.put(:paused, state.paused)

    {:reply, stats, state}
  end

  @impl true
  def handle_call(:clear_queue, _from, state) do
    # Cancel pending safety timers to prevent a stale timeout firing later
    if state.current_ref, do: Process.cancel_timer(state.current_ref)

    {count, _} =
      from(j in EmailQueueJob, where: j.status == "queued")
      |> Repo.update_all(set: [status: "failed", last_error: "Cleared by operator"])

    Logger.warning("Email queue cleared (#{count} jobs parked as failed)")

    new_state = %{state | processing: false, current_job: nil, current_ref: nil}
    {:reply, :ok, new_state}
  end

  @impl true
  def handle_call(:pause, _from, state) do
    Logger.info("Email queue paused")
    {:reply, :ok, %{state | paused: true}}
  end

  @impl true
  def handle_call(:resume, _from, state) do
    Logger.info("Email queue resumed")
    new_state = maybe_start_processing(%{state | paused: false})
    {:reply, :ok, new_state}
  end

  # Process next persisted job — spawns a Task (non-blocking)
  @impl true
  def handle_info(:process_next, state) do
    if state.paused do
      {:noreply, %{state | processing: false}}
    else
      case next_job() do
        nil ->
          {:noreply, %{state | processing: false}}

        job ->
          ref = make_ref()
          spawn_send_task(job, ref)

          Logger.info(
            "Processing email job: #{job.id} #{job.module}.#{job.function} (attempt #{job.attempts + 1}/#{job.max_attempts + 1})"
          )

          # Safety timeout in case the Task hangs
          Process.send_after(self(), {:email_timeout, ref}, @send_timeout_ms)

          {:noreply, %{state | processing: true, current_job: job, current_ref: ref}}
      end
    end
  end

  # Email Task completed successfully
  @impl true
  def handle_info({:email_result, ref, result}, %{current_ref: ref} = state) do
    job = state.current_job
    state = %{state | current_job: nil, current_ref: nil}

    case result do
      :ok ->
        Repo.delete!(job)
        Logger.info("Email sent successfully: #{job.id}")
        new_stats = update_stats(state.stats, :sent, 1)
        schedule_next_processing()
        {:noreply, %{state | stats: new_stats}}

      {:error, reason} ->
        Logger.error("Email failed: #{job.id}, reason: #{inspect(reason)}")
        handle_job_failure(state, job, reason)
    end
  end

  # Stale result from a previous job (after timeout or clear)
  def handle_info({:email_result, _stale_ref, _result}, state), do: {:noreply, state}

  # Email Task timed out
  @impl true
  def handle_info({:email_timeout, ref}, %{current_ref: ref} = state) do
    job = state.current_job
    Logger.warning("Email timed out after #{@send_timeout_ms}ms: #{job.id}")

    state = %{state | current_job: nil, current_ref: nil}
    handle_job_failure(state, job, :timeout)
  end

  # Stale timeout
  def handle_info({:email_timeout, _stale_ref}, state), do: {:noreply, state}

  # Retry: the failed row is already back in "queued" — just keep draining
  @impl true
  def handle_info(:retry_tick, state) do
    new_state = maybe_start_processing(state)
    {:noreply, new_state}
  end

  @impl true
  def handle_info(_msg, state), do: {:noreply, state}

  # Private Functions

  defp do_enqueue({module, function, args, priority, metadata, max_attempts}, state) do
    encoded = Jason.encode!(args)
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    attrs = %{
      module: Atom.to_string(module),
      function: Atom.to_string(function),
      args_json: encoded,
      priority: priority,
      status: "queued",
      attempts: 0,
      max_attempts: max_attempts,
      metadata: metadata,
      enqueued_at: now
    }

    case %EmailQueueJob{} |> EmailQueueJob.changeset(attrs) |> Repo.insert() do
      {:ok, job} ->
        Logger.debug("Email job persisted: #{job.id} (#{module}.#{function})")
        new_state = maybe_start_processing(state)
        {:reply, {:ok, job}, new_state}

      {:error, %Ecto.Changeset{} = changeset} ->
        Logger.error("Email job rejected: #{inspect(changeset.errors)}")
        {:reply, {:error, changeset}, state}
    end
  end

  defp next_job do
    # Single drain process — a plain ordered select is sufficient
    queued_query()
    |> Repo.one()
  end

  defp queued_query do
    from(j in EmailQueueJob,
      where: j.status == "queued",
      order_by: [
        asc:
          fragment(
            "CASE WHEN ? = 'high' THEN 0 WHEN ? = 'normal' THEN 1 ELSE 2 END",
            j.priority,
            j.priority
          ),
        asc: j.enqueued_at,
        asc: j.id
      ],
      limit: 1
    )
  end

  defp maybe_start_processing(state) do
    if not state.processing and not state.paused and has_queued_jobs?() do
      schedule_next_processing(0)
      %{state | processing: true}
    else
      state
    end
  end

  defp has_queued_jobs? do
    Repo.aggregate(queued_query(), :count, :id) > 0
  rescue
    _ -> false
  end

  defp schedule_next_processing(delay \\ nil) do
    delay = delay || get_delay()
    Process.send_after(self(), :process_next, delay)
  end

  defp spawn_send_task(job, ref) do
    Task.Supervisor.start_child(Voile.TaskSupervisor, fn ->
      result = run_job(job)
      send(__MODULE__, {:email_result, ref, result})
    end)
  end

  # Re-materialize and run the persisted {module, function, args} action
  defp run_job(job) do
    args = Jason.decode!(job.args_json)
    module = String.to_existing_atom(job.module)
    function = String.to_existing_atom(job.function)

    apply(module, function, args)
    |> normalize_result()
  rescue
    error -> {:error, Exception.message(error)}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  defp normalize_result({:ok, _result}), do: :ok
  defp normalize_result(:ok), do: :ok
  defp normalize_result({:error, reason}), do: {:error, reason}
  defp normalize_result(other), do: {:error, other}

  # Rows stuck in "processing" after a crash/deploy go back to "queued"
  @doc false
  def recover_stuck_jobs do
    {count, _} =
      from(j in EmailQueueJob, where: j.status == "processing")
      |> Repo.update_all(set: [status: "queued"])

    if count > 0 do
      Logger.warning("Requeued #{count} email job(s) stuck in processing state")
    end

    :ok
  end

  defp handle_job_failure(state, job, reason) do
    new_attempts = job.attempts + 1
    error_message = humanize_reason(reason)

    # Re-fetch: the row may have been cleared/parked while the send ran.
    # Never crash the GenServer over bookkeeping.
    with %EmailQueueJob{} = current <- Repo.get(EmailQueueJob, job.id) do
      changes =
        if new_attempts > job.max_attempts do
          # Park permanently — visible in the DB for inspection
          Logger.error(
            "Email permanently failed after #{job.attempts} retries: #{job.id} #{job.module}.#{job.function}, reason: #{inspect(reason)}"
          )

          %{status: "failed", attempts: new_attempts, last_error: error_message}
        else
          # Keep the row queued; the retry delay is applied via the retry tick
          Logger.info(
            "Scheduling retry for job: #{job.id} (attempt #{new_attempts + 1}/#{job.max_attempts + 1})"
          )

          Process.send_after(self(), :retry_tick, @retry_delay)

          %{status: "queued", attempts: new_attempts, last_error: error_message}
        end

      current
      |> EmailQueueJob.changeset(changes)
      |> Repo.update()
    end

    stat_key = if new_attempts > job.max_attempts, do: :failed, else: :retried
    new_stats = update_stats(state.stats, stat_key, 1)
    schedule_next_processing()
    {:noreply, %{state | stats: new_stats}}
  end

  defp humanize_reason(:timeout), do: "Timed out after #{@send_timeout_ms}ms"
  defp humanize_reason(reason) when is_binary(reason), do: reason
  defp humanize_reason(reason), do: inspect(reason)

  defp update_stats(stats, key, increment) do
    Map.update(stats, key, increment, &(&1 + increment))
  end

  defp get_delay do
    Application.get_env(:voile, :email_queue_delay, @default_delay)
  end

  defp get_max_retries do
    Application.get_env(:voile, :email_queue_max_retries, @default_max_retries)
  end

  defp get_max_queue_size do
    Application.get_env(:voile, :email_queue_max_size, @default_max_queue_size)
  end
end
