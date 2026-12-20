defmodule VoileWeb.Dashboard.Visitor.LogsExportControllerTest do
  # The controller renders CSV synchronously; shared sandbox keeps it simple.
  use VoileWeb.ConnCase, async: false

  import Voile.AccountsFixtures
  import Voile.Factory

  alias Voile.Repo
  alias Voile.Schema.Accounts
  alias Voile.Schema.System.VisitorLog

  setup do
    node_a = Voile.SystemFixtures.node_fixture()
    node_b = Voile.SystemFixtures.node_fixture()

    location_a =
      Repo.insert!(%Voile.Schema.Master.Location{
        location_code: "EXP-LOC-A-#{System.unique_integer([:positive])}",
        location_name: "Export Test Location A",
        location_type: "library",
        node_id: node_a.id
      })

    location_b =
      Repo.insert!(%Voile.Schema.Master.Location{
        location_code: "EXP-LOC-B-#{System.unique_integer([:positive])}",
        location_name: "Export Test Location B",
        location_type: "library",
        node_id: node_b.id
      })

    today = DateTime.utc_now() |> DateTime.truncate(:second)

    log_a =
      Repo.insert!(%VisitorLog{
        visitor_identifier: "EXP0001",
        visitor_name: "Visitor On Node A",
        visitor_origin: "Test Origin",
        check_in_time: today,
        ip_address: "10.0.0.1",
        node_id: node_a.id,
        location_id: location_a.id,
        additional_data: %{"visit_purpose" => "research"}
      })

    Repo.insert!(%VisitorLog{
      visitor_identifier: "EXP0002",
      visitor_name: "Visitor On Node B",
      visitor_origin: "Test Origin",
      check_in_time: today,
      node_id: node_b.id,
      location_id: location_b.id,
      additional_data: %{}
    })

    %{node_a: node_a, node_b: node_b, log_a: log_a, today: today}
  end

  describe "GET /manage/visitor/logs/export" do
    test "requires authentication", %{conn: conn} do
      conn = get(conn, ~p"/manage/visitor/logs/export")
      assert redirected_to(conn) == ~p"/login"
    end

    test "super admin exports logs across all nodes", %{conn: conn} do
      conn = conn |> log_in_user(super_admin_fixture()) |> get(~p"/manage/visitor/logs/export")

      assert conn.status == 200
      assert conn.resp_body =~ "Visitor On Node A"
      assert conn.resp_body =~ "Visitor On Node B"
      # CSV formula guard neutralizes/keeps plain values as expected
      assert conn.resp_body =~ "EXP0001"
      assert conn.resp_body =~ "EXP0002"
    end

    test "non-super admin is restricted to their own node", %{
      conn: conn,
      node_a: node_a
    } do
      staff =
        user_fixture(%{
          node_id: node_a.id,
          confirmed_at: DateTime.utc_now() |> DateTime.truncate(:second),
          fullname: "Staff User",
          phone_number: "081234567890"
        })

      conn = conn |> log_in_user(staff) |> get(~p"/manage/visitor/logs/export")

      assert conn.status == 200
      # Own-node log present, other node's log excluded
      assert conn.resp_body =~ "EXP0001"
      refute conn.resp_body =~ "EXP0002"
    end

    test "respects the from/to date window", %{conn: conn} do
      conn =
        conn
        |> log_in_user(super_admin_fixture())
        |> get(
          ~p"/manage/visitor/logs/export",
          from_date: Date.to_iso8601(Date.utc_today() |> Date.add(1)),
          to_date: Date.to_iso8601(Date.utc_today() |> Date.add(2))
        )

      assert conn.status == 200
      # The window excludes today's logs
      refute conn.resp_body =~ "EXP0001"
      refute conn.resp_body =~ "EXP0002"
    end

    test "search narrows exported rows", %{conn: conn} do
      conn =
        conn
        |> log_in_user(super_admin_fixture())
        |> get(~p"/manage/visitor/logs/export", search: "EXP0002")

      assert conn.status == 200
      assert conn.resp_body =~ "EXP0002"
      refute conn.resp_body =~ "EXP0001"
    end
  end

  # super_admin fixture — the member-type slug gates nothing for super_admin
  # (Authorization.is_super_admin? checks the role, not the member type).
  defp super_admin_fixture do
    user =
      user_fixture(%{
        confirmed_at: DateTime.utc_now() |> DateTime.truncate(:second),
        fullname: "Export Admin",
        phone_number: "081234567890"
      })

    role =
      case Repo.get_by(Voile.Schema.Accounts.Role, name: "super_admin") do
        nil -> insert(:role, name: "super_admin")
        role -> role
      end

    {:ok, _} = VoileWeb.Auth.Authorization.assign_role(user.id, role.id)
    Repo.get!(Accounts.User, user.id)
  end
end
