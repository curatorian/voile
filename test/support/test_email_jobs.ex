defmodule Voile.TestEmailJobs do
  @moduledoc """
  Test-only email job targets for the durable EmailQueue tests.

  The queue stores `{module, function, args}` specs and JSON-encodes the args,
  so test functions accept a unique string token (JSON-safe) and record their
  outcome in a named Agent the tests can poll. A single arity is used for all
  functions so the enqueue-time `function_exported?` check sees real exports.
  """

  use Agent

  def start_link do
    Agent.start_link(fn -> %{} end, name: __MODULE__)
  end

  def record(token, status) do
    Agent.update(__MODULE__, &Map.put(&1, token, status))
  end

  def result(token) do
    Agent.get(__MODULE__, &Map.get(&1, token))
  end

  # Job targets (arity 1 — token)

  def echo_ok(token) do
    record(token, :ok)
    :ok
  end

  def echo_fail(token) do
    record(token, {:error, :smtp_down})
    {:error, :smtp_down}
  end
end
