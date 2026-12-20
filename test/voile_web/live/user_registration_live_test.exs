defmodule VoileWeb.UserRegistrationLiveTest do
  use VoileWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Voile.AccountsFixtures

  alias Voile.Schema.Accounts

  describe "Registration page" do
    test "renders registration page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/register")

      assert html =~ "Register"
      assert html =~ "Log in"
    end

    test "redirects if already logged in", %{conn: conn} do
      result =
        conn
        |> log_in_user(user_fixture())
        |> live(~p"/register")
        |> follow_redirect(conn, "/")

      assert {:ok, _conn} = result
    end

    test "renders errors for invalid data", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/register")

      result =
        lv
        |> element("#registration_form")
        |> render_change(user: %{"email" => "with spaces", "password" => "too short"})

      assert result =~ "Register"
      assert result =~ "must have the @ sign and no spaces"
      assert result =~ "should be at least 12 character"
    end
  end

  describe "register user" do
    test "creates account and navigates to pending confirmation", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/register")

      email = unique_user_email()

      result =
        lv
        |> form("#registration_form",
          user: %{"email" => email, "password" => valid_user_password()}
        )
        |> render_submit()

      # The registration flow no longer auto-logs-in: it navigates to the
      # pending-confirmation page and the account stays unconfirmed.
      assert {:error, {:live_redirect, %{to: to}}} = result

      assert %URI{path: "/users/pending_confirmation", query: query} = URI.parse(to)
      assert URI.decode_query(query) == %{"email" => email}

      user = Accounts.get_user_by_email(email)
      assert user
      assert is_nil(user.confirmed_at)
    end

    test "renders errors for duplicated email", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/register")

      user = user_fixture(%{email: "test@email.com"})

      result =
        lv
        |> form("#registration_form",
          user: %{"email" => user.email, "password" => "valid_password"}
        )
        |> render_submit()

      assert result =~ "has already been taken"
    end
  end

  describe "registration navigation" do
    test "redirects to login page when the Log in button is clicked", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/register")

      {:ok, _login_live, login_html} =
        lv
        |> element("a", "Log in")
        |> render_click()
        |> follow_redirect(conn, ~p"/login")

      assert login_html =~ "Log in"
    end
  end
end
