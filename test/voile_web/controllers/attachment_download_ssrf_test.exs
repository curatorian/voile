defmodule VoileWeb.AttachmentDownloadSSRFTest do
  @moduledoc """
  Regression tests for the SEC-11 fix: the remote-attachment SSRF filter missed
  IPv6 unique-local addresses, IPv4-mapped IPv6 literals (::ffff:10.0.0.1), and
  never resolved hostnames before fetching. Literal-IP cases are tested here
  deterministically; hostname resolution is exercised through unresolvable
  names being rejected conservatively.
  """
  use VoileWeb.ConnCase

  import Voile.AccountsFixtures

  alias Voile.Repo
  alias Voile.Schema.Catalog.Attachment

  # The download route requires an authenticated user; a public attachment is
  # readable by any of them, so a plain user exercises the SSRF filter.
  setup do
    user =
      user_fixture(%{"fullname" => "SSRF Test User", "phone_number" => "081234567890"})

    %{conn: log_in_user(build_conn(), user), user: user}
  end

  defp remote_attachment(url) do
    # .jpg so the attachment changeset (extension allow-list) accepts the
    # record — the SSRF filter under test acts on the URL's host, not the
    # file extension.
    %Attachment{}
    |> Attachment.changeset(%{
      "file_name" => "remote.jpg",
      "original_name" => "remote.jpg",
      "file_path" => url,
      "file_size" => 16,
      "mime_type" => "image/jpeg",
      "file_type" => "image",
      "access_level" => "public",
      "attachable_type" => "asset_vault",
      "attachable_id" => Ecto.UUID.generate()
    })
    |> Repo.insert!()
  end

  @internal_urls [
    # RFC 1918 + metadata endpoint (already covered, kept as guard)
    {"http://10.0.0.1/file.jpg", "private IPv4"},
    {"http://169.254.169.254/latest/meta-data/", "cloud metadata"},
    # SEC-11 additions
    {"http://[fc00::1]/file.jpg", "IPv6 unique-local"},
    {"http://[::ffff:10.0.0.1]/file.jpg", "IPv4-mapped IPv6 literal"},
    {"http://[::ffff:169.254.169.254]/latest", "mapped metadata endpoint"},
    {"http://localhost/file.jpg", "localhost hostname"}
  ]

  for {url, label} <- @internal_urls do
    test "rejects #{label} (#{url})", %{conn: conn} do
      attachment = remote_attachment(unquote(url))

      conn =
        get(conn, ~p"/attachments/#{attachment.id}/download")

      assert conn.status == 403
      assert conn.resp_body =~ "not allowed"
    end
  end

  test "rejects a hostname that does not resolve", %{conn: conn} do
    attachment = remote_attachment("http://sec11-does-not-exist.invalid/file.jpg")

    conn = get(conn, ~p"/attachments/#{attachment.id}/download")

    assert conn.status == 403
  end

  test "rejects non-http schemes outright", %{conn: conn} do
    attachment = remote_attachment("file:///etc/passwd")

    conn = get(conn, ~p"/attachments/#{attachment.id}/download")

    assert conn.status == 400
  end
end
