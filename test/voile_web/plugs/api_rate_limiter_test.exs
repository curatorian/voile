defmodule VoileWeb.Plugs.APIRateLimiterTest do
  @moduledoc """
  Regression tests for the SEC-07 fix: the rate limiter used to run before
  authorization, so per-user limits never applied and every client behind the
  reverse proxy shared one IP-keyed bucket. The pipeline now throttles
  anonymous requests by IP (pre-auth, still covering token brute force) and
  authenticated requests per user (post-auth).
  """
  use VoileWeb.ConnCase, async: true

  import Voile.AccountsFixtures

  alias Voile.Schema.System
  alias VoileWeb.Plugs.APIRateLimiter

  @scale_ms 60_000

  describe "phase gating" do
    test "anonymous phase skips authenticated conns", %{} do
      user = user_fixture()

      conn =
        build_conn(:get, "/api/v1/collections")
        |> assign(:current_user, user)

      result =
        APIRateLimiter.call(
          conn,
          APIRateLimiter.init(limit: 1, scale_ms: @scale_ms, only: :anonymous)
        )

      refute result.halted
    end

    test "authenticated phase skips anonymous conns" do
      conn = build_conn(:get, "/api/v1/collections")

      result =
        APIRateLimiter.call(
          conn,
          APIRateLimiter.init(limit: 1, scale_ms: @scale_ms, only: :authenticated)
        )

      refute result.halted
    end

    test "both phases (default) still process any conn" do
      conn = build_conn(:get, "/api/v1/collections")

      result = APIRateLimiter.call(conn, APIRateLimiter.init(limit: 10, scale_ms: @scale_ms))

      refute result.halted
      assert get_resp_header(result, "x-ratelimit-limit") == ["10"]
    end
  end

  describe "per-user throttling after authorization" do
    setup do
      user = user_fixture()

      {:ok, _token, plain_token} =
        System.create_api_token(user, %{"name" => "heavy-client", "scopes" => ["read"]})

      %{user: user, plain_token: plain_token}
    end

    test "authenticated requests are keyed per user and get the authenticated limit", %{
      conn: conn,
      plain_token: plain_token
    } do
      first =
        conn
        |> put_req_header("authorization", "Bearer #{plain_token}")
        |> get(~p"/api/v1/collections")

      assert first.status == 200
      assert get_resp_header(first, "x-ratelimit-limit") == ["1000"]
    end

    test "a different user's requests do not consume the first user's bucket", %{
      conn: conn,
      plain_token: plain_token
    } do
      other = user_fixture()

      {:ok, _token, other_token} =
        System.create_api_token(other, %{"name" => "other-client", "scopes" => ["read"]})

      _first =
        conn
        |> put_req_header("authorization", "Bearer #{plain_token}")
        |> get(~p"/api/v1/collections")

      second_user_conn =
        conn
        |> put_req_header("authorization", "Bearer #{other_token}")
        |> get(~p"/api/v1/collections")

      assert second_user_conn.status == 200
      assert get_resp_header(second_user_conn, "x-ratelimit-remaining") == ["999"]
    end
  end
end
