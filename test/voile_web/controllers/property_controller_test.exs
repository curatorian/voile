defmodule VoileWeb.PropertyControllerTest do
  use VoileWeb.ConnCase

  import Voile.SchemaMetadataFixtures
  import Voile.MetadataFixtures
  import Voile.AccountsFixtures
  import Voile.Factory

  alias Voile.Repo

  @update_attrs %{
    label: "some updated label",
    local_name: "some updated local_name",
    information: "some updated information"
  }
  @invalid_attrs %{label: nil, local_name: nil, information: nil}

  # The metadata management controllers sit behind the Authorize plug
  # (metadata.manage / metadata.edit), so the test user needs super_admin.
  setup %{conn: conn} do
    user =
      user_fixture(%{
        confirmed_at: DateTime.utc_now() |> DateTime.truncate(:second),
        fullname: "Admin User",
        phone_number: "081234567890"
      })

    {:ok, _} =
      VoileWeb.Auth.Authorization.assign_role(user.id, get_or_create_super_admin_role().id)

    %{conn: log_in_user(conn, user), user: user}
  end

  defp valid_property_attrs(%{user: user}) do
    vocabulary = vocabulary_fixture()

    %{
      information: "some information",
      label: "some label",
      local_name: "some local_name_#{System.unique_integer([:positive])}",
      type_value: "text",
      vocabulary_id: vocabulary.id,
      owner_id: user.id
    }
  end

  describe "index" do
    test "lists all metadata_properties", %{conn: conn} do
      conn = get(conn, ~p"/manage/metaresource/metadata_properties")
      assert html_response(conn, 200) =~ "Property"
    end
  end

  describe "new property" do
    test "renders form", %{conn: conn} do
      conn = get(conn, ~p"/manage/metaresource/metadata_properties/new")
      assert html_response(conn, 200) =~ "New Property"
    end
  end

  describe "create property" do
    test "redirects to show when data is valid", %{conn: conn} = context do
      conn =
        post(conn, ~p"/manage/metaresource/metadata_properties",
          property: valid_property_attrs(context)
        )

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == ~p"/manage/metaresource/metadata_properties/#{id}"

      conn = get(conn, ~p"/manage/metaresource/metadata_properties/#{id}")
      assert html_response(conn, 200) =~ "some label"
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn = post(conn, ~p"/manage/metaresource/metadata_properties", property: @invalid_attrs)
      assert html_response(conn, 200) =~ "New Property"
    end
  end

  describe "edit property" do
    setup [:create_property]

    test "renders form for editing chosen property", %{conn: conn, property: property} do
      conn = get(conn, ~p"/manage/metaresource/metadata_properties/#{property}/edit")
      assert html_response(conn, 200) =~ "Edit Property"
    end
  end

  describe "update property" do
    setup [:create_property]

    test "redirects when data is valid", %{conn: conn, property: property} do
      conn =
        put(conn, ~p"/manage/metaresource/metadata_properties/#{property}",
          property: @update_attrs
        )

      assert redirected_to(conn) == ~p"/manage/metaresource/metadata_properties/#{property}"

      conn = get(conn, ~p"/manage/metaresource/metadata_properties/#{property}")
      assert html_response(conn, 200) =~ "some updated label"
    end

    test "renders errors when data is invalid", %{conn: conn, property: property} do
      conn =
        put(conn, ~p"/manage/metaresource/metadata_properties/#{property}",
          property: @invalid_attrs
        )

      assert html_response(conn, 200) =~ "Edit Property"
    end
  end

  describe "delete property" do
    setup [:create_property]

    test "deletes chosen property", %{conn: conn, property: property} do
      conn = delete(conn, ~p"/manage/metaresource/metadata_properties/#{property}")
      assert redirected_to(conn) == ~p"/manage/metaresource/metadata_properties"

      assert_error_sent 404, fn ->
        get(conn, ~p"/manage/metaresource/metadata_properties/#{property}")
      end
    end
  end

  defp create_property(_) do
    property = property_fixture()
    %{property: property}
  end

  defp get_or_create_super_admin_role do
    case Repo.get_by(Voile.Schema.Accounts.Role, name: "super_admin") do
      nil -> insert(:role, name: "super_admin")
      role -> role
    end
  end
end
