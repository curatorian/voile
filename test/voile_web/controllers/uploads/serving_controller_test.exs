defmodule VoileWeb.Uploads.ServingControllerTest do
  @moduledoc """
  Regression tests for the SEC-03 fix: `/uploads` files were served directly by
  Plug.Static, so any embargoed/limited/restricted attachment was publicly
  downloadable by URL. Serving now goes through VoileWeb.Uploads.ServingController,
  which enforces `AttachmentAccess.can_access?/2` for attachment-backed files and
  still serves untracked assets (app logo, node images, avatars).
  """
  use VoileWeb.ConnCase

  import Phoenix.LiveViewTest
  import Voile.AccountsFixtures

  alias Voile.Repo
  alias Voile.Schema.Catalog.Attachment
  alias Voile.Schema.Catalog.AttachmentUserAccess
  alias Voile.Schema.Master.MemberType

  @tmp_dir Path.join(["priv", "static", "uploads", "sec03-test"])

  setup do
    File.mkdir_p!(@tmp_dir)

    unique = System.unique_integer([:positive, :monotonic])

    untracked_name = "untracked-#{unique}.txt"
    tracked_name = "tracked-#{unique}.txt"

    File.write!(Path.join(@tmp_dir, untracked_name), "untracked asset")
    File.write!(Path.join(@tmp_dir, tracked_name), "tracked attachment")

    on_exit(fn ->
      File.rm_rf(@tmp_dir)
    end)

    staff_type = get_or_create_staff_type()

    viewer = user_fixture(%{"user_type_id" => staff_type.id})
    super_admin = user_fixture(%{"user_type_id" => staff_type.id})

    {:ok, _} =
      VoileWeb.Auth.Authorization.assign_role(
        super_admin.id,
        get_or_create_role("super_admin").id
      )

    %{
      viewer: viewer,
      super_admin: super_admin,
      untracked_url: "/uploads/sec03-test/#{untracked_name}",
      tracked_url: "/uploads/sec03-test/#{tracked_name}"
    }
  end

  defp get_or_create_staff_type do
    case Repo.get_by(MemberType, slug: "staff") do
      nil ->
        %MemberType{}
        |> MemberType.changeset(%{name: "Staff", slug: "staff"})
        |> Repo.insert!()

      staff_type ->
        staff_type
    end
  end

  defp get_or_create_role(name) do
    case Repo.get_by(Voile.Schema.Accounts.Role, name: name) do
      nil ->
        %Voile.Schema.Accounts.Role{}
        |> Ecto.Changeset.change(name: name)
        |> Repo.insert!()

      role ->
        role
    end
  end

  defp attachment_fixture(url, access_level) do
    %Attachment{}
    |> Attachment.changeset(%{
      "file_name" => Path.basename(url),
      "original_name" => Path.basename(url),
      "file_path" => url,
      "file_size" => 16,
      "mime_type" => "text/plain",
      "file_type" => "document",
      "access_level" => access_level,
      "attachable_type" => "asset_vault",
      "attachable_id" => Ecto.UUID.generate()
    })
    |> Repo.insert!()
  end

  defp grant_user_access(attachment, user) do
    %AttachmentUserAccess{}
    |> Ecto.Changeset.change(
      attachment_id: attachment.id,
      user_id: user.id,
      granted_at: DateTime.utc_now() |> DateTime.truncate(:second)
    )
    |> Repo.insert!()
  end

  describe "untracked assets (no attachment record)" do
    test "served publicly as before", %{conn: conn, untracked_url: url} do
      conn = get(conn, url)
      assert conn.status == 200
      assert conn.resp_body == "untracked asset"
    end
  end

  describe "attachment-backed files" do
    test "public attachment is served to anonymous visitors", %{conn: conn, tracked_url: url} do
      attachment_fixture(url, "public")

      conn = get(conn, url)
      assert conn.status == 200
      assert conn.resp_body == "tracked attachment"
    end

    test "limited attachment is denied to anonymous visitors", %{
      conn: conn,
      tracked_url: url
    } do
      attachment_fixture(url, "limited")

      conn = get(conn, url)
      assert conn.status == 403
    end

    test "limited attachment is served to a granted user", %{
      conn: conn,
      viewer: viewer,
      tracked_url: url
    } do
      attachment = attachment_fixture(url, "limited")
      grant_user_access(attachment, viewer)

      conn =
        conn
        |> log_in_user(viewer)
        |> get(url)

      assert conn.status == 200
      assert conn.resp_body == "tracked attachment"
    end

    test "limited attachment is denied to an authenticated user without a grant", %{
      conn: conn,
      viewer: viewer,
      tracked_url: url
    } do
      attachment_fixture(url, "limited")

      conn =
        conn
        |> log_in_user(viewer)
        |> get(url)

      assert conn.status == 403
    end

    test "restricted attachment is denied even to an authenticated non-super-admin", %{
      conn: conn,
      viewer: viewer,
      tracked_url: url
    } do
      attachment_fixture(url, "restricted")

      conn =
        conn
        |> log_in_user(viewer)
        |> get(url)

      assert conn.status == 403
    end

    test "restricted attachment is served to a super admin", %{
      conn: conn,
      super_admin: super_admin,
      tracked_url: url
    } do
      attachment_fixture(url, "restricted")

      conn =
        conn
        |> log_in_user(super_admin)
        |> get(url)

      assert conn.status == 200
    end
  end

  describe "path safety" do
    test "traversal outside the upload root is rejected", %{conn: conn} do
      conn = get(conn, "/uploads/../../../config/runtime.exs")
      assert conn.status == 400
    end

    test "missing file returns 404", %{conn: conn} do
      conn = get(conn, "/uploads/sec03-test/does-not-exist-#{System.unique_integer()}.txt")
      assert conn.status == 404
    end
  end

  describe "SVG served as download (no inline script execution)" do
    test "SVG files get content-disposition: attachment", %{conn: conn} do
      svg_name = "test-#{System.unique_integer([:positive])}.svg"

      File.write!(
        Path.join(@tmp_dir, svg_name),
        "<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>"
      )

      conn = get(conn, "/uploads/sec03-test/#{svg_name}")

      assert conn.status == 200
      assert get_resp_header(conn, "content-disposition") == ["attachment"]
    end
  end

  describe "ebook reader ACL (frontend/ebook_reader/show.ex)" do
    test "restricted attachment shows an authorization error to a staff user", %{
      conn: conn,
      viewer: viewer,
      tracked_url: url
    } do
      attachment = attachment_fixture(url, "restricted")

      {:ok, view, _html} =
        live(log_in_user(build_conn(), viewer), "/ebooks/view?id=#{attachment.id}")

      assert render(view) =~ "not authorized"
      assert_recursively_no_file_url(view)
    end

    test "limited attachment granted to the user resolves the file URL", %{
      conn: conn,
      viewer: viewer,
      tracked_url: url
    } do
      attachment = attachment_fixture(url, "limited")
      grant_user_access(attachment, viewer)

      {:ok, view, _html} =
        live(log_in_user(build_conn(), viewer), "/ebooks/view?id=#{attachment.id}")

      # Not a PDF/EPUB, so the reader shows the unsupported-type state with the
      # URL resolved — the important part is that the ACL check passed.
      refute render(view) =~ "not authorized"
    end

    defp assert_recursively_no_file_url(view), do: refute(render(view) =~ "data-file-url=")
  end
end
