defmodule VoileWeb.Frontend.DetailACLTest do
  @moduledoc """
  Regression tests for the SEC-15 fix: the frontend collection/item detail
  pages loaded by raw ID without checking `status` — draft, pending, archived
  and private collections were fully readable by UUID. Only published +
  public (or public/restricted for items) collections are now viewable.
  """
  use VoileWeb.ConnCase

  import Phoenix.LiveViewTest
  import Voile.CatalogFixtures

  alias Voile.Task.Catalog.{Collection, Items}

  describe "collection detail loader (context level)" do
    test "published + public collection is loadable" do
      collection = collection_fixture(%{status: "published", access_level: "public"})

      assert match?(
               {:ok, _collection, _items, _pages},
               Collection.load_collection_with_items(collection.id)
             )
    end

    test "draft, pending, archived and private collections are denied" do
      draft = collection_fixture(%{status: "draft", access_level: "public"})
      pending = collection_fixture(%{status: "pending", access_level: "public"})
      archived = collection_fixture(%{status: "archived", access_level: "public"})
      private = collection_fixture(%{status: "published", access_level: "private"})

      for collection <- [draft, pending, archived, private] do
        assert {:error, :access_denied} = Collection.load_collection_with_items(collection.id)
      end
    end
  end

  describe "item detail loader (context level)" do
    test "item of a published public collection is loadable" do
      collection = collection_fixture(%{status: "published", access_level: "public"})
      item = item_fixture(%{collection_id: collection.id})

      assert match?({:ok, _item, _related}, Items.load_item_with_related(item.id))
    end

    test "items of draft/pending/archived/private collections are denied" do
      draft = collection_fixture(%{status: "draft", access_level: "public"})
      pending = collection_fixture(%{status: "pending", access_level: "public"})
      archived = collection_fixture(%{status: "archived", access_level: "public"})
      private = collection_fixture(%{status: "published", access_level: "private"})
      restricted_draft = collection_fixture(%{status: "draft", access_level: "restricted"})

      for collection <- [draft, pending, archived, private, restricted_draft] do
        item = item_fixture(%{collection_id: collection.id})
        assert {:error, :access_denied} = Items.load_item_with_related(item.id)
      end
    end

    test "item of a published restricted collection is allowed (existing semantics)" do
      collection = collection_fixture(%{status: "published", access_level: "restricted"})
      item = item_fixture(%{collection_id: collection.id})

      assert match?({:ok, _item, _related}, Items.load_item_with_related(item.id))
    end
  end

  describe "live pages (smoke: positive renders, negative redirects away)" do
    test "published public collection page renders", %{conn: conn} do
      collection = collection_fixture(%{status: "published", access_level: "public"})

      {:ok, view, _html} = live(conn, ~p"/collections/#{collection.id}")
      assert render_async(view) =~ collection.title
    end

    test "draft collection page navigates away to the listing", %{conn: conn} do
      collection = collection_fixture(%{status: "draft", access_level: "public"})

      {:ok, view, _html} = live(conn, ~p"/collections/#{collection.id}")
      assert_redirect(view, "/collections")
    end

    test "item of a draft collection page navigates away to the listing", %{conn: conn} do
      collection = collection_fixture(%{status: "draft", access_level: "public"})
      item = item_fixture(%{collection_id: collection.id})

      {:ok, view, _html} = live(conn, ~p"/items/#{item.id}")
      assert_redirect(view, "/items")
    end
  end
end
