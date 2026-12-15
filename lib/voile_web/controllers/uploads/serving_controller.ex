defmodule VoileWeb.Uploads.ServingController do
  @moduledoc """
  Serves files from the local `/uploads` storage with attachment ACL enforcement.

  Local uploads used to be exposed directly by `Plug.Static`, which bypassed the
  attachment access-control model entirely: anyone who obtained (or guessed) a
  file URL could download embargoed, limited, or restricted attachments without
  any authentication. This controller takes over `/uploads/*` from the static
  plug:

    * If the URL maps to one or more `Catalog.Attachment` records, the request is
      allowed only when the requesting user passes
      `Voile.Catalog.AttachmentAccess.can_access?/2` (access level, embargo
      windows, role/user grants, super-admin override).
    * Untracked assets (app logo, node images, user avatars — files uploaded via
      `Client.Storage` without an attachment record) are served as before, since
      they carry no access-control metadata.

  The physical path is confined to `priv/static/uploads` (same traversal guard
  as `Client.Storage.Local.delete/2`).
  """

  use VoileWeb, :controller

  import Ecto.Query

  alias Voile.Catalog.AttachmentAccess
  alias Voile.Repo
  alias Voile.Schema.Catalog.Attachment

  @upload_root Path.expand(Path.join([:code.priv_dir(:voile), "static", "uploads"]))

  def serve(conn, %{"path" => path_segments}) do
    url_path = Path.join(path_segments)

    case physical_path(url_path) do
      {:ok, file_path} ->
        if File.exists?(file_path) do
          serve_file(conn, url_path, file_path)
        else
          send_plain(conn, 404, "Not found")
        end

      :error ->
        send_plain(conn, 400, "Invalid path")
    end
  end

  def serve(_conn, _params), do: raise(ArgumentError, "expected uploads path segments")

  # ── Access control ──────────────────────────────────────────────────────────

  defp serve_file(conn, url_path, file_path) do
    url = "/uploads/" <> url_path
    content_type = MIME.from_path(file_path)

    cond do
      attachments_for_url(url) == [] ->
        # Untracked asset (app logo, node image, user avatar, leftovers) — no
        # access-control metadata exists for it; serve as before.
        conn
        |> put_resp_content_type(content_type)
        |> put_resp_header("cache-control", "public, max-age=86400")
        |> maybe_force_svg_download(content_type)
        |> send_file(200, file_path)

      user_can_access?(attachments_for_url(url), requesting_user(conn)) ->
        # Attachment-backed: cache privately and briefly so a revocation takes
        # effect quickly while still absorbing bursts.
        conn
        |> put_resp_content_type(content_type)
        |> put_resp_header("cache-control", "private, max-age=60")
        |> maybe_force_svg_download(content_type)
        |> send_file(200, file_path)

      true ->
        send_plain(conn, 403, "You are not authorized to access this file")
    end
  end

  # SVG executes as a document when rendered inline, so any stored SVG could
  # carry script. Force a download instead of inline rendering; SVG uploads are
  # rare and thumbnails should be raster formats.
  defp maybe_force_svg_download(conn, "image/svg+xml") do
    put_resp_header(conn, "content-disposition", "attachment")
  end

  defp maybe_force_svg_download(conn, _content_type), do: conn

  defp requesting_user(conn) do
    case conn.assigns[:current_scope] do
      %{user: user} when not is_nil(user) -> user
      _ -> nil
    end
  end

  # A single physical file may be referenced by several attachment records
  # (legacy imports stored bare filenames; the same URL can be re-registered).
  # Any record granting access allows the file — a public record makes the file
  # publicly reachable regardless of sibling records, so matching the most
  # permissive record is the honest model.
  defp attachments_for_url(url) do
    legacy_url = "/uploads/attachments/" <> Path.basename(url)

    Repo.all(
      from a in Attachment,
        where: a.file_path == ^url or a.file_path == ^legacy_url
    )
  end

  defp user_can_access?(attachments, user) do
    Enum.any?(attachments, &AttachmentAccess.can_access?(&1, user))
  end

  # ── Path safety ─────────────────────────────────────────────────────────────

  defp physical_path(url_path) do
    # The route glob already strips the "/uploads" prefix, so it must be
    # re-added here: the physical root is priv/static/uploads.
    file_path = Path.expand(Path.join([:code.priv_dir(:voile), "static", "uploads", url_path]))

    if String.starts_with?(file_path, @upload_root <> "/") do
      {:ok, file_path}
    else
      :error
    end
  end

  defp send_plain(conn, status, message) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(status, message)
  end
end
