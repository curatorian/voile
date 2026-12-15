defmodule VoileWeb.UserAuthIPCaptureTest do
  @moduledoc """
  Regression tests for the SEC-10 fix: the client-IP capture used to trust the
  leftmost X-Forwarded-For entry (client-controlled and spoofable) once the
  direct peer was a trusted proxy, and the trusted-proxy list had no IPv6
  ranges. The chain is now walked right-to-left skipping trusted hops, and
  IPv6 loopback/ULA/link-local are trusted by default.
  """
  use VoileWeb.ConnCase

  import Voile.AccountsFixtures

  defp with_remote_ip(conn, ip), do: %{conn | remote_ip: ip}

  defp last_login_ip(user), do: Voile.Repo.reload!(user).last_login_ip

  describe "right-to-left X-Forwarded-For walk" do
    test "spoofed leftmost entry is ignored; the rightmost non-trusted hop wins", %{
      conn: conn
    } do
      user = user_fixture()

      conn =
        conn
        |> with_remote_ip({127, 0, 0, 1})
        |> put_req_header("x-forwarded-for", "6.6.6.6, 203.0.113.99")
        |> VoileWeb.UserAuth.log_in_user(user)

      assert last_login_ip(user) == "203.0.113.99"
    end

    test "the leftmost entry wins when it is the only non-trusted hop", %{conn: conn} do
      user = user_fixture()

      conn =
        conn
        |> with_remote_ip({127, 0, 0, 1})
        |> put_req_header("x-forwarded-for", "198.51.100.7, 10.0.0.5")
        |> VoileWeb.UserAuth.log_in_user(user)

      assert last_login_ip(user) == "198.51.100.7"
    end

    test "an all-trusted chain falls back to the peer address", %{conn: conn} do
      user = user_fixture()

      conn =
        conn
        |> with_remote_ip({127, 0, 0, 1})
        |> put_req_header("x-forwarded-for", "10.0.0.5, 192.168.1.9")
        |> VoileWeb.UserAuth.log_in_user(user)

      assert last_login_ip(user) == "127.0.0.1"
    end
  end

  describe "IPv6 trusted proxies" do
    test "an IPv6 link-local peer is treated as a proxy and its XFF used", %{conn: conn} do
      user = user_fixture()

      conn =
        conn
        |> with_remote_ip({0xFE80, 0, 0, 0, 0, 0, 0, 1})
        |> put_req_header("x-forwarded-for", "203.0.113.42")
        |> VoileWeb.UserAuth.log_in_user(user)

      assert last_login_ip(user) == "203.0.113.42"
    end

    test "an IPv6 ULA peer is treated as a proxy", %{conn: conn} do
      user = user_fixture()

      conn =
        conn
        |> with_remote_ip({0xFDFE, 0, 0, 0, 0, 0, 0, 1})
        |> put_req_header("x-forwarded-for", "203.0.113.77")
        |> VoileWeb.UserAuth.log_in_user(user)

      assert last_login_ip(user) == "203.0.113.77"
    end

    test "an IPv6 public peer is NOT a proxy — its address is recorded directly", %{conn: conn} do
      user = user_fixture()

      conn =
        conn
        |> with_remote_ip({0x2001, 0xDB8, 0, 0, 0, 0, 0, 42})
        |> put_req_header("x-forwarded-for", "203.0.113.5")
        |> VoileWeb.UserAuth.log_in_user(user)

      assert last_login_ip(user) == "2001:db8::2a"
    end
  end
end
