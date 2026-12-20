defmodule Voile.Catalog.CollectionUpdateTest do
  use Voile.DataCase, async: false

  alias Voile.Schema.Catalog
  import Voile.CatalogFixtures
  import Voile.AccountsFixtures

  describe "update_collection/3" do
    test "updates a collection whose items are not preloaded" do
      collection = collection_fixture()
      item = item_fixture(%{collection_id: collection.id})
      not_preloaded = Catalog.get_collection!(collection.id)

      assert {:ok, updated} =
               Catalog.update_collection(not_preloaded, %{
                 "title" => "Updated Title",
                 "items" => %{
                   "0" => %{
                     "id" => item.id,
                     "item_code" => item.item_code,
                     "location" => "Updated Location"
                   }
                 }
               })

      assert updated.title == "Updated Title"
      assert Enum.any?(updated.items, &(&1.location == "Updated Location"))
    end

    test "rejects a duplicate collection_code with a changeset error" do
      collection = collection_fixture(%{collection_code: "DUP-CODE-001"})
      collection_fixture(%{collection_code: "DUP-CODE-002"})

      assert {:error, changeset} =
               Catalog.update_collection(collection, %{"collection_code" => "DUP-CODE-002"})

      assert "has already been taken" in errors_on(changeset).collection_code
    end
  end

  describe "create_collection/2" do
    test "rejects a duplicate collection_code with a changeset error" do
      collection_fixture(%{collection_code: "CREATE-DUP-001"})

      assert {:error, changeset} =
               Catalog.create_collection(%{
                 "title" => "Dup Code Collection",
                 "description" => "some description",
                 "status" => "draft",
                 "access_level" => "public",
                 "thumbnail" => "some thumbnail",
                 "collection_code" => "CREATE-DUP-001",
                 "creator_id" => creator_id(),
                 "type_id" => type_id(),
                 "unit_id" => unit_id()
               })

      assert "has already been taken" in errors_on(changeset).collection_code
    end

    defp creator_id, do: Voile.MasterFixtures.creator_fixture().id
    defp type_id, do: Voile.MetadataFixtures.resource_class_fixture().id
    defp unit_id, do: Voile.SystemFixtures.node_fixture().id
  end
end
