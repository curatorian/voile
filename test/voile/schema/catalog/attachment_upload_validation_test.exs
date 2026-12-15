defmodule Voile.Schema.Catalog.AttachmentUploadValidationTest do
  @moduledoc """
  Regression tests for the SEC-12 fix: the configured upload cap
  (`attachment_max_file_size`) and MIME allow-list
  (`attachment_allowed_file_types`) existed in config but were never enforced
  server-side, and image/PDF uploads were not checked against their magic
  bytes — a client-controlled content type was trusted as-is.
  """
  use Voile.DataCase

  alias Voile.CatalogFixtures
  alias Voile.Schema.Catalog

  describe "changeset-level validation" do
    test "rejects files larger than attachment_max_file_size" do
      collection = CatalogFixtures.collection_fixture()

      {:error, changeset} =
        Catalog.create_attachment(collection, %{
          file_url: "/uploads/attachments/big.pdf",
          filename: "big.pdf",
          content_type: "application/pdf",
          description: "too large",
          file_size: Application.get_env(:voile, :attachment_max_file_size) + 1
        })

      assert ["exceeds the maximum allowed file size" <> _rest] = errors_on(changeset).file_size
    end

    test "rejects extensions outside attachment_allowed_file_types" do
      collection = CatalogFixtures.collection_fixture()

      {:error, changeset} =
        Catalog.create_attachment(collection, %{
          file_url: "/uploads/attachments/payload.exe",
          filename: "payload.exe",
          content_type: "application/x-msdownload",
          description: "not allowed",
          file_size: 1024
        })

      assert ["has a file type (.exe) that is not allowed"] = errors_on(changeset).file_name
    end

    test "accepts configured types (pdf, jpeg, csv)" do
      collection = CatalogFixtures.collection_fixture()

      for {filename, mime} <- [
            {"document.pdf", "application/pdf"},
            {"scan.jpg", "image/jpeg"},
            {"data.csv", "text/csv"}
          ] do
        {:ok, attachment} =
          Catalog.create_attachment(collection, %{
            file_url: "/uploads/attachments/#{filename}",
            filename: filename,
            content_type: mime,
            description: "configured type",
            file_size: 1024
          })

        assert attachment.file_name == filename
      end
    end
  end

  describe "magic-byte verification on image/PDF uploads" do
    setup do
      upload_dir = Path.expand("priv/static/uploads/sec12-test")
      File.mkdir_p!(upload_dir)

      on_exit(fn -> File.rm_rf(upload_dir) end)

      %{upload_dir: upload_dir}
    end

    test "rejects a non-image payload claiming to be a PNG", %{upload_dir: upload_dir} do
      collection = CatalogFixtures.collection_fixture()

      path = Path.join(upload_dir, "evil.png")
      File.write!(path, "definitely not a png header")

      {:error, changeset} =
        Catalog.create_attachment(collection, %{
          upload: %Plug.Upload{path: path, filename: "evil.png", content_type: "image/png"},
          description: "mismatch"
        })

      assert ["file content does not match the declared type (image/png)" <> _rest] =
               errors_on(changeset).mime_type
    end

    test "rejects a text file claiming to be a PDF", %{upload_dir: upload_dir} do
      collection = CatalogFixtures.collection_fixture()

      path = Path.join(upload_dir, "evil.pdf")
      File.write!(path, "plain text, not a pdf")

      {:error, changeset} =
        Catalog.create_attachment(collection, %{
          upload: %Plug.Upload{path: path, filename: "evil.pdf", content_type: "application/pdf"},
          description: "mismatch"
        })

      assert ["file content does not match the declared type (application/pdf)" <> _rest] =
               errors_on(changeset).mime_type
    end

    test "accepts a real PNG payload", %{upload_dir: upload_dir} do
      collection = CatalogFixtures.collection_fixture()

      path = Path.join(upload_dir, "real.png")

      # Minimal valid PNG signature (the full file need not be a decodable
      # image — only the signature is checked).
      File.write!(path, <<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, "rest of png data">>)

      {:ok, attachment} =
        Catalog.create_attachment(collection, %{
          upload: %Plug.Upload{path: path, filename: "real.png", content_type: "image/png"},
          description: "valid png"
        })

      assert attachment.mime_type == "image/png"
    end
  end
end
