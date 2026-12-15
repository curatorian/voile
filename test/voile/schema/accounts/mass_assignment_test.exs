defmodule Voile.Schema.Accounts.MassAssignmentTest do
  @moduledoc """
  Regression tests for the SEC-02 mass-assignment fix: raw client form params
  (registration, self-service profile save, onboarding) can never set
  privileged user fields — member type (the staff/administrator slugs gate the
  `/manage` dashboard), node, confirmation status, login metadata, expiry, or
  suspension state.
  """
  use Voile.DataCase

  import Voile.AccountsFixtures

  alias Voile.AccountsFixtures
  alias Voile.Repo
  alias Voile.Schema.Accounts
  alias Voile.Schema.Accounts.User
  alias Voile.Schema.Master.MemberType
  alias Voile.SystemFixtures

  # The setting cache lives in persistent_term (VM-global, not rolled back by
  # the sandbox). Read during this test would otherwise leak the sandboxed node
  # id into later tests, so it must be erased synchronously before this test
  # ends (on_exit alone races with the next test's cache read).
  defp erase_default_node_cache do
    :persistent_term.erase({Voile.Schema.System, :setting_cache, "default_node_id"})
  end

  setup do
    # `register_user/1` falls back to the `default_node_id` setting for the
    # node assignment — point it at a real node so the insert satisfies the FK.
    node = SystemFixtures.node_fixture()

    {:ok, _} =
      Voile.Schema.System.upsert_setting("default_node_id", Integer.to_string(node.id))

    on_exit(&erase_default_node_cache/0)

    staff_type =
      %MemberType{}
      |> MemberType.changeset(%{
        name: "Staff #{System.unique_integer([:positive])}",
        slug: "staff-#{System.unique_integer([:positive])}"
      })
      |> Repo.insert!()

    privileged_type =
      %MemberType{}
      |> MemberType.changeset(%{
        name: "Administrator #{System.unique_integer([:positive])}",
        slug: "administrator-#{System.unique_integer([:positive])}"
      })
      |> Repo.insert!()

    other_node = SystemFixtures.node_fixture()

    %{
      node: node,
      other_node: other_node,
      staff_type: staff_type,
      privileged_type: privileged_type
    }
  end

  describe "register_user_from_form/1 (public registration page)" do
    test "strips client-controlled privileged fields from crafted params", %{
      node: node,
      other_node: other_node,
      privileged_type: privileged_type
    } do
      crafted = %{
        "email" => unique_user_email(),
        "username" => "crafted_#{System.unique_integer([:positive])}",
        "password" => valid_user_password(),
        "fullname" => "Crafted Attacker",
        # Privilege-escalation attempts via a crafted LiveView event payload:
        "user_type_id" => privileged_type.id,
        "node_id" => other_node.id,
        "confirmed_at" => DateTime.utc_now() |> DateTime.truncate(:second),
        "last_login" => DateTime.utc_now() |> DateTime.truncate(:second),
        "last_login_ip" => "203.0.113.7",
        "expiry_date" => ~D[2099-01-01]
      }

      {:ok, user} = Accounts.register_user_from_form(crafted)

      # Member type is server-assigned (Guest is not seeded in the test DB, so
      # it stays unset) — never the crafted administrative type.
      refute user.user_type_id == privileged_type.id
      refute user.confirmed_at
      assert user.node_id == node.id
      refute user.expiry_date
      refute user.last_login_ip
      # Non-privileged form fields still apply.
      assert user.fullname == "Crafted Attacker"

      erase_default_node_cache()
    end

    test "falls back to the seeded Guest member type instead of the crafted one" do
      guest =
        %MemberType{}
        |> MemberType.changeset(%{
          name: "Guest #{System.unique_integer([:positive])}",
          slug: "guest"
        })
        |> Repo.insert!()

      {:ok, user} =
        Accounts.register_user_from_form(%{
          "email" => unique_user_email(),
          "username" => "guest_#{System.unique_integer([:positive])}",
          "password" => valid_user_password(),
          "user_type_id" => "00000000-0000-0000-0000-000000000099"
        })

      assert user.user_type_id == guest.id

      erase_default_node_cache()
    end
  end

  describe "register_user/1 (trusted server-side callers)" do
    test "still applies server-provided privileged fields (OAuth, CSV import)", %{
      other_node: other_node,
      privileged_type: privileged_type
    } do
      confirmed_at = DateTime.utc_now() |> DateTime.truncate(:second)

      {:ok, user} =
        Accounts.register_user(%{
          "email" => unique_user_email(),
          "username" => "trusted_#{System.unique_integer([:positive])}",
          "password" => valid_user_password(),
          "user_type_id" => privileged_type.id,
          "node_id" => other_node.id,
          "confirmed_at" => confirmed_at
        })

      assert user.user_type_id == privileged_type.id
      assert user.node_id == other_node.id
      assert user.confirmed_at == confirmed_at
    end
  end

  describe "update_profile_user/2 (member self-service profile save)" do
    test "applies profile fields but ignores privileged fields from raw params", %{
      other_node: other_node,
      privileged_type: privileged_type
    } do
      user = user_fixture()
      original_email = user.email

      crafted = %{
        "fullname" => "Updated Name",
        "phone_number" => "+62-812-3456-7890",
        "address" => "Jl. Kenangan No. 1",
        # Privilege-escalation attempts via a crafted LiveView event payload:
        "user_type_id" => privileged_type.id,
        "node_id" => other_node.id,
        "confirmed_at" => DateTime.utc_now() |> DateTime.truncate(:second),
        "email" => "attacker-controlled@example.com",
        "password" => valid_user_password(),
        "expiry_date" => ~D[2099-01-01],
        "last_login_ip" => "203.0.113.7"
      }

      {:ok, updated} = Accounts.update_profile_user(user, crafted)

      assert updated.fullname == "Updated Name"
      assert updated.phone_number == "+62-812-3456-7890"
      assert updated.address == "Jl. Kenangan No. 1"
      # Privileged fields untouched:
      refute updated.user_type_id == privileged_type.id
      refute updated.confirmed_at
      assert updated.email == original_email
      assert updated.node_id == user.node_id
      refute updated.expiry_date
      refute updated.last_login_ip
      assert updated.hashed_password == user.hashed_password
    end
  end

  describe "onboarding_changeset/2" do
    test "does not cast user_type_id (member type is derived server-side from identifier)" do
      changeset =
        User.onboarding_changeset(%User{}, %{
          "fullname" => "Onboarded User",
          "phone_number" => "081234567890",
          "user_type_id" => "00000000-0000-0000-0000-000000000001"
        })

      refute Ecto.Changeset.get_field(changeset, :user_type_id)
    end
  end

  test "user fixtures keep working through the trusted register_user/1 path", %{
    privileged_type: privileged_type,
    node: _node
  } do
    user = AccountsFixtures.user_fixture(%{"user_type_id" => privileged_type.id})
    assert user.user_type_id == privileged_type.id
  end
end
