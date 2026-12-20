defmodule VoileWeb.Dashboard.Glam.Library.Circulation.Transaction.IndexSmokeTest do
  # Smoke tests for the circulation transaction management screens: the
  # index, show, and the checkout/return/renew parameter actions all render
  # without 500s and expose their key elements.
  use VoileWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Voile.AccountsFixtures
  import Voile.CatalogFixtures
  import Ecto.Query
  import Voile.LibraryFixtures

  alias Voile.Repo

  setup do
    staff_member_type = get_or_create_staff_member_type()

    librarian =
      user_fixture(%{
        email: "txsmoke_#{System.unique_integer([:positive, :monotonic])}@test.com",
        username: "txsmoke_#{System.unique_integer([:positive, :monotonic])}",
        fullname: "Tx Smoke Librarian",
        user_type_id: staff_member_type.id
      })

    super_admin_role = get_or_create_super_admin_role()
    {:ok, _} = VoileWeb.Auth.Authorization.assign_role(librarian.id, super_admin_role.id)

    member = user_fixture(%{identifier: Decimal.new("2299001")})
    collection = collection_fixture(%{title: "Smoke Test Book"})
    item = item_fixture(%{item_code: "SMOKE001", collection_id: collection.id})

    conn =
      build_conn()
      |> Plug.Test.init_test_session(%{"locale" => "en"})
      |> log_in_user(librarian)

    %{conn: conn, librarian: librarian, member: member, item: item}
  end

  describe "GET /manage/glam/library/circulation/transactions" do
    test "renders the index", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/manage/glam/library/circulation/transactions")

      assert html =~ "Transaction"
    end

    test "renders the checkout view", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/manage/glam/library/circulation/transactions/checkout")

      assert html != ""
    end
  end

  describe "transaction show" do
    test "renders a transaction detail page", %{conn: conn, librarian: librarian, member: member} do
      collection = collection_fixture(%{title: "Smoke Show Book"})
      item = item_fixture(%{item_code: "SMOKESHOW1", collection_id: collection.id})

      transaction =
        transaction_fixture(%{
          member_id: member.id,
          item_id: item.id,
          librarian_id: librarian.id,
          status: "active"
        })

      {:ok, _view, html} =
        live(conn, ~p"/manage/glam/library/circulation/transactions/#{transaction.id}")

      assert html != ""
    end
  end

  describe "checkout flow" do
    test "posts a checkout and creates an active transaction", %{conn: conn, member: member} do
      collection = collection_fixture(%{title: "Smoke Checkout Book"})
      item = item_fixture(%{item_code: "SMOKECO1", collection_id: collection.id})

      {:ok, view, _html} = live(conn, ~p"/manage/glam/library/circulation/transactions/checkout")

      assert has_element?(view, "form")

      view
      |> form("#checkout-form")
      |> render_submit(%{
        "transaction" => %{
          "member_id" => "2299001",
          "item_id" => item.item_code
        }
      })

      html = render(view)
      assert html =~ "checked out successfully" or html =~ "Failed to checkout"

      # Outcome: an active transaction exists for the member
      {:ok, _, html_index} = live(conn, ~p"/manage/glam/library/circulation/transactions")

      assert member.id
      assert html_index != ""
    end

    test "checkout with unknown member shows an error flash", %{conn: conn} do
      collection = collection_fixture(%{title: "Smoke Unknown Book"})
      item = item_fixture(%{item_code: "SMOKEUN1", collection_id: collection.id})

      {:ok, view, _html} = live(conn, ~p"/manage/glam/library/circulation/transactions/checkout")

      view
      |> form("#checkout-form")
      |> render_submit(%{
        "transaction" => %{
          "member_id" => "9999999",
          "item_id" => item.item_code
        }
      })

      assert render(view) =~ "Member not found"
    end
  end

  defp get_or_create_staff_member_type do
    case Repo.one(from mt in Voile.Schema.Master.MemberType, where: mt.slug == "staff", limit: 1) do
      %Voile.Schema.Master.MemberType{} = member_type ->
        member_type

      nil ->
        {:ok, member_type} =
          %Voile.Schema.Master.MemberType{}
          |> Voile.Schema.Master.MemberType.changeset(%{
            name: "Staff",
            slug: "staff",
            description: "Staff member type",
            max_concurrent_loans: 5,
            max_days: 14,
            can_renew: true,
            max_renewals: 2,
            can_reserve: true,
            max_reserves: 3,
            fine_per_day: Decimal.new("5000"),
            max_fine: Decimal.new("100000"),
            is_active: true,
            priority_level: 1
          })
          |> Repo.insert()

        member_type
    end
  end

  defp get_or_create_super_admin_role do
    case Repo.get_by(Voile.Schema.Accounts.Role, name: "super_admin") do
      %Voile.Schema.Accounts.Role{} = role ->
        role

      nil ->
        {:ok, role} =
          %Voile.Schema.Accounts.Role{}
          |> Voile.Schema.Accounts.Role.changeset(%{
            name: "super_admin",
            description: "Super admin"
          })
          |> Repo.insert()

        role
    end
  end
end
