defmodule VoileWeb.HealthControllerTest do
  use VoileWeb.ConnCase, async: true

  test "GET /health returns 200 with database status", %{conn: conn} do
    conn = get(conn, ~p"/health")

    assert conn.status == 200
    assert %{"status" => "ok", "database" => "up"} = Jason.decode!(conn.resp_body)
  end
end
