defmodule VoileWeb.Frontend.ItemsTest do
  # async: false — the LiveView loads items in its own process, which needs
  # the shared-mode sandbox connection.
  use VoileWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Voile.CatalogFixtures

  # The frontend catalog only exposes items whose collection is published.
  defp published_collection do
    collection_fixture(%{status: "published", title: "Public Collection"})
  end

  describe "GET /items" do
    test "renders the browse page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/items")

      assert html =~ "Browse Items"
    end

    test "lists items", %{conn: conn} do
      collection = published_collection()
      item = item_fixture(%{item_code: "FRONTITEM77", collection_id: collection.id})

      {:ok, lv, _html} = live(conn, ~p"/items")

      # items are loaded asynchronously after mount
      assert render_async(lv) =~ item.item_code
    end
  end

  describe "GET /items/:id" do
    test "shows the item", %{conn: conn} do
      collection = published_collection()
      item = item_fixture(%{item_code: "SHOWITEM42", collection_id: collection.id})

      {:ok, lv, _html} = live(conn, ~p"/items/#{item.id}")

      # the item is loaded asynchronously after mount
      assert render_async(lv) =~ item.item_code
    end
  end
end
