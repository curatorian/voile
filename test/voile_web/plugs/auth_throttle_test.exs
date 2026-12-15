defmodule VoileWeb.Plugs.AuthThrottleTest do
  @moduledoc """
  Regression tests for the SEC-09 fix: the unauthenticated auth endpoints
  (login POST, magic-link login, and the email-sending LiveView flows) had no
  brute-force throttling at all.
  """
  use VoileWeb.ConnCase, async: true

  import Voile.AccountsFixtures

  alias VoileWeb.Plugs.AuthThrottle

  describe "check/4" do
    test "allows up to the limit, then denies" do
      ip = {192, 0, 2, 200}

      results =
        for _ <- 1..11 do
          AuthThrottle.check("login_test", ip, 10, 60_000)
        end

      assert Enum.count(results, &(&1 == :ok)) == 10
      assert [{:deny, _}] = Enum.filter(results, &match?({:deny, _}, &1))
    end

    test "keys are per-action and per-IP" do
      ip_a = {192, 0, 2, 201}
      ip_b = {192, 0, 2, 202}

      for _ <- 1..10, do: AuthThrottle.check("isolated", ip_a, 10, 60_000)
      assert :ok = AuthThrottle.check("isolated", ip_b, 10, 60_000)
      assert :ok = AuthThrottle.check("other_action", ip_a, 10, 60_000)
    end

    test "public search endpoint throttles after the limit (SEC-14)" do
      conn = %{build_conn() | remote_ip: {192, 0, 2, 220}}

      for _ <- 1..60 do
        get(conn, "/search?q=test")
      end

      throttled = get(conn, "/search?q=test")

      assert throttled.status == 302
      assert redirected_to(throttled) == "/search"
    end

    test "OAI endpoint returns 429 text after the limit (SEC-14)" do
      conn = %{build_conn() | remote_ip: {192, 0, 2, 221}}

      for _ <- 1..120 do
        get(conn, "/api/oai?verb=Identify")
      end

      throttled = get(conn, "/api/oai?verb=Identify")

      assert throttled.status == 429
    end
  end

  describe "plug halts throttled requests" do
    test "a throttled IP gets a 302 redirect with a flash instead of processing", %{conn: conn} do
      user = user_fixture(%{"fullname" => "Throttle Test", "phone_number" => "081234567890"})

      conn = %{conn | remote_ip: {192, 0, 2, 210}}

      for _ <- 1..10 do
        _conn =
          post(conn, ~p"/users/log_in", %{
            "user" => %{"email" => "wrong@example.com", "password" => "nope123456789"}
          })
      end

      throttled =
        conn
        |> post(~p"/users/log_in", %{
          "user" => %{"email" => user.email, "password" => "hello world!"}
        })

      assert throttled.status == 302
      assert Phoenix.Flash.get(throttled.assigns.flash, :error) =~ "Too many attempts"
      # The correct credentials must NOT have logged the user in.
      refute get_session(throttled, :user_token)
    end
  end
end
