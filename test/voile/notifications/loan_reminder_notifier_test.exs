defmodule Voile.Notifications.LoanReminderNotifierTest do
  use Voile.DataCase, async: true

  alias Voile.Notifications.LoanReminderNotifier
  alias Voile.Repo
  import Voile.LibraryFixtures

  describe "broadcast_loan_reminder/2" do
    test "broadcasts loan reminder with correct structure" do
      member_id = Voile.AccountsFixtures.user_fixture().id

      transaction =
        transaction_fixture(%{
          member_id: member_id,
          due_date: DateTime.add(DateTime.utc_now(), 3 * 24 * 60 * 60, :second),
          status: "active"
        })
        |> Repo.preload([:member, item: [:collection]])

      # Subscribe to member's topic
      Phoenix.PubSub.subscribe(Voile.PubSub, "member:#{member_id}:loan_reminders")

      # Broadcast
      LoanReminderNotifier.broadcast_loan_reminder(transaction, 3)

      # Assert message received
      assert_receive {:loan_reminder, notification_data}
      assert notification_data.transaction_id == transaction.id
      assert notification_data.days_until_due == 3
      assert notification_data.is_overdue == false
    end
  end

  describe "broadcast_overdue_notification/2" do
    test "broadcasts overdue notification" do
      member_id = Voile.AccountsFixtures.user_fixture().id

      transaction =
        transaction_fixture(%{
          member_id: member_id,
          transaction_date: DateTime.add(DateTime.utc_now(), -7 * 24 * 60 * 60, :second),
          due_date: DateTime.add(DateTime.utc_now(), -2 * 24 * 60 * 60, :second),
          status: "active"
        })
        |> Repo.preload([:member, item: [:collection]])

      Phoenix.PubSub.subscribe(Voile.PubSub, "member:#{member_id}:loan_reminders")

      LoanReminderNotifier.broadcast_overdue_notification(transaction, 2)

      assert_receive {:loan_overdue, notification_data}
      assert notification_data.days_overdue == 2
    end
  end

  describe "subscribe_to_member_notifications/1" do
    test "subscribes to member-specific topic" do
      member_id = Voile.AccountsFixtures.user_fixture().id

      assert :ok = LoanReminderNotifier.subscribe_to_member_notifications(member_id)

      # Test by broadcasting and receiving
      Phoenix.PubSub.broadcast(
        Voile.PubSub,
        "member:#{member_id}:loan_reminders",
        {:test_message, "hello"}
      )

      assert_receive {:test_message, "hello"}
    end
  end
end
