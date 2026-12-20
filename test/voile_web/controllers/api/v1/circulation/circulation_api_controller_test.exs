defmodule VoileWeb.API.V1.Circulation.CirculationApiControllerTest do
  # async: false — shares the API rate limiter ETS counters keyed by IP.
  use VoileWeb.ConnCase, async: false

  import Voile.AccountsFixtures
  import Voile.CatalogFixtures
  import Voile.Factory
  import Voile.LibraryFixtures
  import Voile.SystemFixtures

  setup do
    user = user_fixture(%{identifier: Decimal.new("2211001")})

    {:ok, _token, plain_token} =
      Voile.Schema.System.create_api_token(user, %{
        "name" => "circulation-test",
        "scopes" => ["read"]
      })

    conn = put_req_header(build_conn(), "authorization", "Bearer #{plain_token}")

    %{conn: conn, user: user}
  end

  describe "GET /api/v1/circulation/:identifier" do
    test "returns member circulation summary", %{conn: conn, user: user} do
      collection = collection_fixture(%{title: "Circ API Book"})
      item = item_fixture(%{item_code: "CIRCAPIT1", collection_id: collection.id})
      librarian = user_fixture()

      transaction =
        transaction_fixture(%{
          member_id: user.id,
          item_id: item.id,
          librarian_id: librarian.id,
          status: "active"
        })

      conn = get(conn, ~p"/api/v1/circulation/2211001")

      assert %{"data" => body} = json_response(conn, 200)
      assert body["user"]["email"] == user.email

      active_ids = Enum.map(body["active_transactions"], & &1["id"])
      assert transaction.id in active_ids
    end

    test "returns 404 for an unknown identifier", %{conn: conn} do
      conn = get(conn, ~p"/api/v1/circulation/9999999")
      assert conn.status == 404
    end
  end

  describe "GET /api/v1/circulation/:identifier/transactions" do
    test "lists active transactions for the member", %{conn: conn, user: user} do
      collection = collection_fixture(%{title: "Circ Tx Book"})
      item = item_fixture(%{item_code: "CIRCTX1", collection_id: collection.id})
      librarian = user_fixture()

      transaction =
        transaction_fixture(%{
          member_id: user.id,
          item_id: item.id,
          librarian_id: librarian.id,
          status: "active"
        })

      conn = get(conn, ~p"/api/v1/circulation/2211001/transactions")

      assert %{"data" => data} = json_response(conn, 200)
      ids = Enum.map(data, & &1["id"])
      assert transaction.id in ids
    end
  end

  describe "GET /api/v1/circulation/:identifier/fines" do
    test "lists unpaid fines for the member", %{conn: conn, user: user} do
      fine =
        fine_fixture(%{member_id: user.id, fine_status: "pending", balance: Decimal.new("5000")})

      conn = get(conn, ~p"/api/v1/circulation/2211001/fines")

      assert %{"data" => data} = json_response(conn, 200)
      fine_ids = Enum.map(data, & &1["id"])
      assert fine.id in fine_ids
    end
  end
end
