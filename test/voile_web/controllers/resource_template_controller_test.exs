defmodule VoileWeb.ResourceTemplateControllerTest do
  use VoileWeb.ConnCase

  import Voile.MetadataFixtures
  import Voile.AccountsFixtures
  import Voile.Factory

  alias Voile.Repo

  # The ResourceTemplateController only implements index/show/delete —
  # creating and editing templates happens in the ResourceTemplateLive
  # LiveViews, which have their own flows. New/edit routes here are
  # LiveView routes, not controller actions.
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

  describe "index" do
    test "lists all resource_template", %{conn: conn} do
      conn = get(conn, ~p"/manage/metaresource/resource_template")
      assert html_response(conn, 200) =~ "Resource template"
    end
  end

  describe "show resource_template" do
    test "shows the chosen resource_template", %{conn: conn} do
      resource_template = resource_template_fixture()
      conn = get(conn, ~p"/manage/metaresource/resource_template/#{resource_template}")
      assert html_response(conn, 200) =~ resource_template.label
    end
  end

  describe "delete resource_template" do
    test "deletes chosen resource_template", %{conn: conn} do
      resource_template = resource_template_fixture()

      conn = delete(conn, ~p"/manage/metaresource/resource_template/#{resource_template}")
      assert redirected_to(conn) == ~p"/manage/metaresource/resource_template"

      assert_error_sent 404, fn ->
        get(conn, ~p"/manage/metaresource/resource_template/#{resource_template}")
      end
    end
  end

  defp get_or_create_super_admin_role do
    case Repo.get_by(Voile.Schema.Accounts.Role, name: "super_admin") do
      nil -> insert(:role, name: "super_admin")
      role -> role
    end
  end
end
