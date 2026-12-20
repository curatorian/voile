defmodule VoileWeb.HealthController do
  use VoileWeb, :controller

  @doc """
  Liveness/readiness probe for load balancers and container health checks.

  Reports whether the app can reach its database. Returns 200 when healthy,
  503 otherwise — callers should treat any non-200 as "not ready".
  """
  def index(conn, _params) do
    case database_healthy?() do
      true ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(200, Jason.encode!(%{status: "ok", database: "up"}))

      false ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(503, Jason.encode!(%{status: "unavailable", database: "down"}))
    end
  end

  defp database_healthy? do
    Ecto.Adapters.SQL.query(Voile.Repo, "SELECT 1", [], timeout: 2_000)

    true
  rescue
    _ -> false
  end
end
