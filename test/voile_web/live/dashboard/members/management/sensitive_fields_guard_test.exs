defmodule VoileWeb.Dashboard.Members.Management.SensitiveFieldsGuardTest do
  @moduledoc """
  Regression tests for the SEC-02 fix: server-side enforcement of the Edit
  Member tab restrictions. Librarians (no `users.update` permission) cannot
  change privileged member fields, change other members' passwords, delete
  members, or suspend/unsuspend accounts — even with crafted LiveView events.
  """
  use VoileWeb.ConnCase

  import Phoenix.LiveViewTest
  import Voile.AccountsFixtures

  alias Voile.Repo
  alias Voile.Schema.Accounts.User
  alias Voile.Schema.Master.MemberType
  alias Voile.SystemFixtures
  alias VoileWeb.Auth.Authorization

  setup do
    node = SystemFixtures.node_fixture()

    # The dashboard gate admits member-type slugs "administrator" and "staff".
    staff_type = get_or_create_member_type("staff", "Staff")

    privileged_type =
      %MemberType{}
      |> MemberType.changeset(%{
        name: "Administrator #{System.unique_integer([:positive])}",
        slug: "administrator-#{System.unique_integer([:positive])}"
      })
      |> Repo.insert!()

    suffix = System.unique_integer([:positive, :monotonic])

    # Editor WITHOUT users.update (librarian role), passing the staff gate.
    librarian =
      user_fixture(%{
        email: "librarian_#{suffix}@test.com",
        username: "librarian_#{suffix}",
        fullname: "Test Librarian",
        phone_number: "081234567890",
        user_type_id: staff_type.id,
        node_id: node.id
      })

    {:ok, _} = Authorization.assign_role(librarian.id, get_or_create_role("librarian").id)

    # The members.lookup permission comes from the seeded librarian role; grant
    # it directly so this test does not depend on the seed matrix.
    members_lookup_permission =
      case Repo.get_by(Voile.Schema.Accounts.Permission, name: "members.lookup") do
        nil ->
          %Voile.Schema.Accounts.Permission{}
          |> Ecto.Changeset.change(name: "members.lookup", resource: "members", action: "lookup")
          |> Repo.insert!()

        permission ->
          permission
      end

    {:ok, _} = Authorization.grant_permission(librarian.id, members_lookup_permission.id)

    # Editor WITH users.update — granted as a direct user permission so the
    # test does not depend on the seeded role-permission matrix.
    suffix = suffix + 1

    admin =
      user_fixture(%{
        email: "admin_#{suffix}@test.com",
        username: "admin_#{suffix}",
        fullname: "Test Admin",
        phone_number: "081234567891",
        user_type_id: staff_type.id,
        node_id: node.id
      })

    users_update_permission =
      case Repo.get_by(Voile.Schema.Accounts.Permission, name: "users.update") do
        nil ->
          %Voile.Schema.Accounts.Permission{}
          |> Ecto.Changeset.change(name: "users.update", resource: "users", action: "update")
          |> Repo.insert!()

        permission ->
          permission
      end

    {:ok, _} = Authorization.grant_permission(admin.id, users_update_permission.id)

    {:ok, _} = Authorization.grant_permission(admin.id, members_lookup_permission.id)

    # The member being edited, with a sensitive member type to protect.
    member =
      user_fixture(%{
        email: "target_#{suffix}@test.com",
        username: "target_#{suffix}",
        fullname: "Target Member",
        phone_number: "081234567892",
        user_type_id: staff_type.id,
        node_id: node.id
      })

    %{
      conn: log_in_user(build_conn(), librarian),
      node: node,
      staff_type: staff_type,
      privileged_type: privileged_type,
      librarian: librarian,
      admin: admin,
      member: member
    }
  end

  defp get_or_create_member_type(slug, name) do
    case Repo.get_by(MemberType, slug: slug) do
      nil ->
        %MemberType{}
        |> MemberType.changeset(%{name: name, slug: slug})
        |> Repo.insert!()

      member_type ->
        member_type
    end
  end

  defp get_or_create_role(name) do
    case Repo.get_by(Voile.Schema.Accounts.Role, name: name) do
      nil ->
        %Voile.Schema.Accounts.Role{}
        |> Ecto.Changeset.change(name: name)
        |> Repo.insert!()

      role ->
        role
    end
  end

  describe "update_member: sensitive-field stripping for non-privileged editors" do
    test "librarian (no users.update) cannot set privileged fields, profile fields still save", %{
      conn: conn,
      member: member,
      privileged_type: privileged_type
    } do
      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      crafted = %{
        "fullname" => "Crafted Librarian Edit",
        "user_type_id" => privileged_type.id,
        "confirmed_at" => DateTime.utc_now() |> DateTime.truncate(:second),
        "expiry_date" => "2099-01-01",
        "role_ids" => []
      }

      render_submit(view, "update_member", %{"user" => crafted})

      updated = Repo.reload!(member)

      assert updated.fullname == "Crafted Librarian Edit"
      refute updated.user_type_id == privileged_type.id
      refute updated.confirmed_at
      refute updated.expiry_date
    end

    test "admin (users.update) can still set privileged fields", %{
      admin: admin,
      member: member,
      privileged_type: privileged_type
    } do
      conn = log_in_user(build_conn(), admin)

      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      render_submit(view, "update_member", %{
        "user" => %{
          "fullname" => member.fullname,
          "user_type_id" => privileged_type.id,
          "role_ids" => []
        }
      })

      updated = Repo.reload!(member)
      assert updated.user_type_id == privileged_type.id
    end
  end

  describe "change_password: server-side users.update guard" do
    test "librarian cannot change another member's password", %{
      conn: conn,
      member: member
    } do
      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      render_submit(view, "change_password", %{
        "new_password" => "attacker-password-123",
        "confirm_password" => "attacker-password-123"
      })

      assert render(view) =~ "Access denied"

      updated = Repo.reload!(member)
      assert User.valid_password?(updated, valid_user_password())
      refute User.valid_password?(updated, "attacker-password-123")
    end

    test "admin (users.update) can change another member's password", %{
      admin: admin,
      member: member
    } do
      conn = log_in_user(build_conn(), admin)

      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      render_submit(view, "change_password", %{
        "new_password" => "admin-reset-password-1",
        "confirm_password" => "admin-reset-password-1"
      })

      updated = Repo.reload!(member)
      assert User.valid_password?(updated, "admin-reset-password-1")
    end
  end

  describe "delete_member_confirm: server-side super-admin guard" do
    test "librarian cannot delete a member", %{conn: conn, member: member} do
      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      render_submit(view, "delete_member_confirm", %{})

      assert Repo.reload!(member)
    end
  end

  describe "confirm_suspend: server-side users.update guard" do
    test "librarian cannot suspend a member", %{conn: conn, member: member} do
      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      render_submit(view, "confirm_suspend", %{
        "suspend" => %{"suspension_reason" => "crafted", "suspension_ends_at" => ""}
      })

      updated = Repo.reload!(member)
      refute updated.manually_suspended
    end

    test "admin (users.update) can suspend a member", %{admin: admin, member: member} do
      conn = log_in_user(build_conn(), admin)

      {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

      render_submit(view, "confirm_suspend", %{
        "suspend" => %{"suspension_reason" => "policy violation", "suspension_ends_at" => ""}
      })

      updated = Repo.reload!(member)
      assert updated.manually_suspended
    end
  end

  describe "members.lookup page gate (SEC-16)" do
    test "a staff user without members.lookup is redirected with Access Denied on the index", %{
      node: node
    } do
      suffix = System.unique_integer([:positive, :monotonic])

      outsider =
        user_fixture(%{
          email: "outsider_#{suffix}@test.com",
          username: "outsider_#{suffix}",
          fullname: "Staff Without Lookup",
          phone_number: "081234567899",
          user_type_id: get_or_create_member_type("staff", "Staff").id,
          node_id: node.id
        })

      conn = log_in_user(build_conn(), outsider)

      # The gate pushes the visitor away from the member PII lists — assert
      # the redirect target (the flash message rides along to /manage).
      assert {:error, {:live_redirect, %{to: "/manage", flash: _flash}}} =
               live(conn, ~p"/manage/members/management")
    end
  end

  test "suspend flow still records the suspending actor (admin path)", %{
    admin: admin,
    member: member
  } do
    conn = log_in_user(build_conn(), admin)

    {:ok, view, _html} = live(conn, ~p"/manage/members/management/#{member.id}")

    render_submit(view, "confirm_suspend", %{
      "suspend" => %{"suspension_reason" => "policy violation", "suspension_ends_at" => ""}
    })

    updated = Repo.reload!(member) |> Repo.preload(:suspended_by)
    assert updated.suspended_by_id == admin.id
  end
end
