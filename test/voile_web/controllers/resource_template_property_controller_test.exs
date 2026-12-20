defmodule VoileWeb.ResourceTemplatePropertyControllerTest do
  use VoileWeb.ConnCase

  import Voile.MetadataFixtures
  import Voile.SchemaMetadataFixtures
  import Voile.AccountsFixtures
  import Voile.Factory

  alias Voile.Repo

  @create_attrs %{position: 42}
  @update_attrs %{position: 43, override_label: "some updated override_label"}
  @invalid_attrs %{position: nil, property_id: nil}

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

  defp valid_attrs(context) do
    property = property_fixture()
    resource_template = resource_template_fixture()

    Map.merge(@create_attrs, %{
      property_id: property.id,
      template_id: resource_template.id,
      override_label: "some override_label"
    })
    |> then(&Map.put(context, :attrs, &1))
    |> Map.get(:attrs)
  end

  describe "index" do
    test "lists all resource_template_property", %{conn: conn} do
      conn = get(conn, ~p"/manage/metaresource/resource_templ_property")
      assert html_response(conn, 200) =~ "Template property"
    end
  end

  describe "new resource_template_property" do
    test "renders form", %{conn: conn} do
      conn = get(conn, ~p"/manage/metaresource/resource_templ_property/new")
      assert html_response(conn, 200) =~ "New Resource template property"
    end
  end

  describe "create resource_template_property" do
    test "redirects to show when data is valid", %{conn: conn} = context do
      attrs = valid_attrs(context)

      conn =
        post(conn, ~p"/manage/metaresource/resource_templ_property",
          resource_template_property: attrs
        )

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == ~p"/manage/metaresource/resource_templ_property/#{id}"

      conn = get(conn, ~p"/manage/metaresource/resource_templ_property/#{id}")
      assert html_response(conn, 200) =~ "42"
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn =
        post(conn, ~p"/manage/metaresource/resource_templ_property",
          resource_template_property: @invalid_attrs
        )

      assert html_response(conn, 200) =~ "New Resource template property"
    end
  end

  describe "edit resource_template_property" do
    setup [:create_resource_template_property]

    test "renders form for editing chosen resource_template_property", %{
      conn: conn,
      resource_template_property: resource_template_property
    } do
      conn =
        get(
          conn,
          ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}/edit"
        )

      assert html_response(conn, 200) =~ "Edit Resource template property"
    end
  end

  describe "update resource_template_property" do
    setup [:create_resource_template_property]

    test "redirects when data is valid", %{
      conn: conn,
      resource_template_property: resource_template_property
    } do
      conn =
        put(conn, ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}",
          resource_template_property: @update_attrs
        )

      assert redirected_to(conn) ==
               ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}"

      conn =
        get(conn, ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}")

      assert html_response(conn, 200) =~ "some updated override_label"
    end

    test "renders errors when data is invalid", %{
      conn: conn,
      resource_template_property: resource_template_property
    } do
      conn =
        put(conn, ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}",
          resource_template_property: @invalid_attrs
        )

      assert html_response(conn, 200) =~ "Edit Resource template property"
    end
  end

  describe "delete resource_template_property" do
    setup [:create_resource_template_property]

    test "deletes chosen resource_template_property", %{
      conn: conn,
      resource_template_property: resource_template_property
    } do
      conn =
        delete(
          conn,
          ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}"
        )

      assert redirected_to(conn) == ~p"/manage/metaresource/resource_templ_property"

      assert_error_sent 404, fn ->
        get(conn, ~p"/manage/metaresource/resource_templ_property/#{resource_template_property}")
      end
    end
  end

  defp create_resource_template_property(_) do
    resource_template_property = resource_template_property_fixture()
    %{resource_template_property: resource_template_property}
  end

  defp get_or_create_super_admin_role do
    case Repo.get_by(Voile.Schema.Accounts.Role, name: "super_admin") do
      nil -> insert(:role, name: "super_admin")
      role -> role
    end
  end
end
