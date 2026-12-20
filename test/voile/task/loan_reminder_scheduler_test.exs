defmodule Voile.Task.LoanReminderSchedulerTest do
  use ExUnit.Case, async: true

  alias Voile.Task.LoanReminderScheduler

  @timezone "Asia/Jakarta"
  @hour 8

  # WIB is UTC+7 — build a UTC instant for a given WIB wall clock.
  defp wib(year, month, day, hour, minute \\ 0) do
    DateTime.new!(Date.new!(year, month, day), Time.new!(hour, minute, 0), @timezone)
    |> DateTime.shift_zone!("Etc/UTC")
  end

  describe "ms_until_next_run/4" do
    test "targets today's 8 AM WIB when it is still in the future" do
      # 6:30 WIB → today 8:00 WIB is 1.5h away
      now = wib(2026, 12, 21, 6, 30)

      ms = LoanReminderScheduler.ms_until_next_run(now, @hour, @timezone)

      assert ms == 90 * 60 * 1000
    end

    test "targets tomorrow's 8 AM WIB when today's slot has passed" do
      # 9:00 WIB → next run is tomorrow 8:00 WIB (23h away)
      now = wib(2026, 12, 21, 9, 0)

      ms = LoanReminderScheduler.ms_until_next_run(now, @hour, @timezone)

      assert ms == 23 * 60 * 60 * 1000
    end

    test "fires immediately (clamped) at exactly the run hour" do
      # At 8:00 WIB sharp — today's slot already passed (eq counts as passed)
      now = wib(2026, 12, 21, 8, 0)

      ms = LoanReminderScheduler.ms_until_next_run(now, @hour, @timezone)

      assert ms == 24 * 60 * 60 * 1000
    end

    test "rolls correctly across month boundaries" do
      # 9:00 WIB on Dec 31 → next run Jan 1, 8:00 WIB = 23h
      now = wib(2026, 12, 31, 9, 0)

      ms = LoanReminderScheduler.ms_until_next_run(now, @hour, @timezone)

      assert ms == 23 * 60 * 60 * 1000
    end

    test "respects a custom hour" do
      # 5:00 WIB with a 14:00 run hour → 9h away
      now = wib(2026, 12, 21, 5, 0)

      ms = LoanReminderScheduler.ms_until_next_run(now, 14, @timezone)

      assert ms == 9 * 60 * 60 * 1000
    end

    test "always returns at least 1ms" do
      # One second before the run hour — diff would be 1000ms; the clamp
      # guarantees a strictly positive value even at sub-second precision
      now = wib(2026, 12, 21, 7, 59) |> DateTime.add(59, :second)

      ms = LoanReminderScheduler.ms_until_next_run(now, @hour, @timezone)

      assert ms >= 1
    end
  end
end
