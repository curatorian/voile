defmodule Voile.Schema.SearchTest do
  use Voile.DataCase

  alias Voile.Schema.Search
  import Voile.CatalogFixtures

  describe "search_collections/2" do
    test "returns collections matching title" do
      collection = collection_fixture(%{title: "Astronomy Handbook"})

      assert %{results: results, total: total} = Search.search_collections("astronomy", %{})
      assert is_list(results)
      assert is_integer(total)
      assert collection.id in Enum.map(results, & &1.id)
    end

    test "respects status filters" do
      published = collection_fixture(%{title: "Filterable Title", status: "published"})
      collection_fixture(%{title: "Filterable Title", status: "draft"})

      assert %{results: results} =
               Search.search_collections("filterable", %{filters: %{status: "published"}})

      assert Enum.map(results, & &1.id) == [published.id]
    end

    test "handles pagination correctly" do
      for i <- 1..7, do: collection_fixture(%{title: "Paginated Volume #{i}"})

      page_1 = Search.search_collections("paginated volume", %{page: 1, per_page: 5})
      page_2 = Search.search_collections("paginated volume", %{page: 2, per_page: 5})

      assert page_1.page == 1
      assert page_2.page == 2
      assert length(page_1.results) == 5
      assert length(page_2.results) == 2
      assert page_1.total == 7
    end
  end

  describe "search_items/2" do
    test "returns items matching criteria" do
      item = item_fixture(%{item_code: "UNIQITEM123"})

      assert %{results: results, total: total} = Search.search_items("uniqitem123", %{})
      assert is_list(results)
      assert is_integer(total)
      assert item.id in Enum.map(results, & &1.id)
    end

    test "applies availability filters" do
      available = item_fixture(%{item_code: "AVAILFILT1", availability: "available"})
      item_fixture(%{item_code: "AVAILFILT2", availability: "loaned"})

      assert %{results: results} =
               Search.search_items("availfilt", %{filters: %{availability: "available"}})

      assert Enum.map(results, & &1.id) == [available.id]
    end
  end

  describe "universal_search/2" do
    test "returns combined results from collections and items" do
      collection_fixture(%{title: "Combined History Book"})
      collection = collection_fixture(%{title: "Combined History Reader"})
      item_fixture(%{item_code: "COMBHIST1", collection_id: collection.id})

      results = Search.universal_search("combined hist", %{})

      assert Map.has_key?(results, :collections)
      assert Map.has_key?(results, :items)
      assert Map.has_key?(results, :total_results)
      assert results.total_results == results.collections.total + results.items.total
      assert results.total_results >= 2
    end
  end

  describe "advanced_search/2" do
    test "searches with specific field criteria" do
      collection_fixture(%{title: "Science Frontiers"})

      results = Search.advanced_search(%{title: "science"}, %{type: :collections})

      assert Map.has_key?(results, :results)
      assert Map.has_key?(results, :total)
      assert results.total >= 1
    end

    test "handles both collections and items search" do
      collection = collection_fixture(%{title: "Both Worlds"})
      item_fixture(%{item_code: "BOTHWORLD1", collection_id: collection.id})

      results = Search.advanced_search(%{title: "both worlds"}, %{type: :both})

      assert Map.has_key?(results, :collections)
      assert Map.has_key?(results, :items)
      assert Map.has_key?(results, :total_results)
      assert results.total_results == results.collections.total + results.items.total
      assert results.total_results >= 1
    end
  end
end
