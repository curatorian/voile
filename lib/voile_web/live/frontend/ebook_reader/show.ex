defmodule VoileWeb.Frontend.EbookReader.Show do
  @moduledoc """
  Simple LiveView to render a PDF e-book either from a local static path
  (e.g. `/uploads/...`) or from a public S3 URL.

  Usage:
    /ebooks/view?url=/uploads/files/ab/1234.pdf
    /ebooks/view?url=https://bucket.example.com/folder/book.pdf
  """

  use VoileWeb, :live_view

  # Require logged-in users with Admin/Staff member types to access the reader
  on_mount {VoileWeb.UserAuth,
            :require_authenticated_verified_member_organization_or_verified_staff_user}

  alias Voile.Schema.Catalog

  @impl true
  def mount(params, _session, socket) do
    user = requesting_user(socket)

    case fetch_attachment(params["id"], user) do
      {:ok, attachment} ->
        # Asset-vault/folder attachments have no collection to link back to.
        collection_id =
          case attachment.attachable do
            %{id: id} -> id
            _ -> nil
          end

        socket =
          socket
          |> assign(:file_url, nil)
          |> assign(:loading, false)
          |> assign(:page_title, gettext("E-Book Reader"))
          |> assign(:collection_id, collection_id)

        {:ok, socket}

      {:error, reason} ->
        {:ok,
         socket
         |> assign(:file_url, nil)
         |> assign(:loading, false)
         |> assign(:page_title, gettext("E-Book Reader"))
         |> assign(:collection_id, nil)
         |> assign(:mount_error, reason)}
    end
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket = assign(socket, :page_title, gettext("E-Book Reader"))

    # Only resolve files through attachment id, which enforces access control.
    # Direct ?url= / ?file_url= params are rejected to prevent arbitrary URL
    # injection and access-control bypass.
    if id = params["id"] do
      case fetch_attachment_url(id, requesting_user(socket)) do
        {:ok, download_path} ->
          file_type = detect_file_type(download_path)
          {:noreply, assign(socket, :file_url, download_path) |> assign(:file_type, file_type)}

        {:error, reason} ->
          {:noreply,
           socket
           |> put_flash(:error, reason)
           |> assign(:file_url, nil)
           |> assign(:file_type, nil)}
      end
    else
      {:noreply, assign(socket, :file_url, nil) |> assign(:file_type, nil)}
    end
  end

  defp requesting_user(socket) do
    case socket.assigns[:current_scope] do
      %{user: user} when not is_nil(user) -> user
      _ -> nil
    end
  end

  # Fetch + ACL: the reader previously resolved any attachment id and handed
  # over the raw /uploads URL or a presigned S3 URL without checking the
  # attachment access-control model. Every resolution now requires
  # AttachmentAccess.can_access?/2, same as the download controller.
  defp fetch_attachment(id, user) do
    try do
      attachment = Catalog.get_attachment!(id)

      if Voile.Catalog.AttachmentAccess.can_access?(attachment, user) do
        {:ok, attachment}
      else
        {:error, gettext("You are not authorized to access this attachment")}
      end
    rescue
      Ecto.NoResultsError -> {:error, gettext("Attachment not found")}
    end
  end

  defp fetch_attachment_url(id, user) do
    with {:ok, attachment} <- fetch_attachment(id, user) do
      resolve_file(attachment)
    end
  end

  defp resolve_file(attachment) do
    fp = attachment.file_path

    cond do
      is_binary(fp) and String.starts_with?(fp, "/uploads") ->
        # Local file — serve the ACL-checked /uploads URL. The fetch itself is
        # routed through VoileWeb.Uploads.ServingController, which re-checks
        # the attachment access control on every request.
        {:ok, fp}

      is_binary(fp) and
          (String.starts_with?(fp, "http://") or
             String.starts_with?(fp, "https://")) ->
        # Remote file (S3-like) - presign the underlying key
        file_key = Client.Storage.S3.extract_file_key_from_url(fp)

        case Client.Storage.presign(file_key) do
          {:ok, url} -> {:ok, url}
          {:error, reason} -> {:error, reason}
        end

      true ->
        {:error, gettext("Unsupported attachment path")}
    end
  end

  defp detect_file_type(url) do
    url
    |> String.trim()
    |> URI.parse()
    |> Map.get(:path, "")
    |> String.downcase()
    |> case do
      path ->
        cond do
          String.ends_with?(path, ".pdf") -> "pdf"
          String.ends_with?(path, ".epub") -> "epub"
          true -> "unknown"
        end
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="h-screen flex flex-col max-w-7xl mx-auto">
        <div class="bg-white dark:bg-gray-800 border-b border-gray-200 dark:border-gray-700 px-4 py-3 flex justify-between items-center">
          <div class="flex items-center gap-4">
            <%= if @collection_id do %>
              <.link
                navigate={~p"/collections/#{@collection_id}"}
                class="text-sm text-gray-600 dark:text-gray-400 hover:text-voile-primary"
              >
                {gettext("← Back")}
              </.link>
            <% end %>
            <h1 class="text-lg font-semibold text-gray-800 dark:text-gray-200">
              {gettext("E-Book Reader")}
            </h1>
          </div>

          <%= if @file_url && @file_type in ["pdf", "epub"] do %>
            <div class="flex gap-2">
              <a
                href={@file_url}
                target="_blank"
                rel="noopener noreferrer"
                class="px-3 py-1.5 text-sm bg-voile-primary text-white rounded hover:bg-voile-primary-dark transition-colors"
                title="Open in new tab"
              >
                <span class="hidden sm:inline">{gettext("Open in Tab")}</span>
                <span class="sm:hidden">{gettext("Open")}</span>
              </a>
              <a
                href={@file_url}
                download
                class="px-3 py-1.5 text-sm border border-gray-300 dark:border-gray-600 rounded hover:bg-gray-50 dark:hover:bg-gray-700 transition-colors"
                title="Download file"
              >
                <span class="hidden sm:inline">{gettext("Download")}</span>
                <span class="sm:hidden">{gettext("⬇")}</span>
              </a>
            </div>
          <% end %>
        </div>

        <%= if @file_url && @file_type in ["pdf", "epub"] do %>
          <div class="flex-1 overflow-hidden">
            <div
              id="ebook-reader"
              phx-hook="EbookReader"
              data-file-url={@file_url}
              data-file-type={@file_type}
              class="w-full h-full"
            >
            </div>
          </div>
        <% else %>
          <div class="flex-1 flex items-center justify-center p-6">
            <div class="max-w-md text-center p-8 bg-white dark:bg-gray-800 rounded-lg shadow">
              <div class="text-5xl mb-4">📚</div>

              <h2 class="text-xl font-semibold mb-2 text-gray-800 dark:text-gray-200">
                {cond do
                  assigns[:mount_error] -> gettext("Cannot open attachment")
                  @file_url -> gettext("Unsupported File Type")
                  true -> gettext("No File Selected")
                end}
              </h2>

              <p class="text-gray-600 dark:text-gray-400">
                <%= if assigns[:mount_error] do %>
                  {@mount_error}
                <% else %>
                  <%= if @file_url do %>
                    {gettext("Only PDF and EPUB files are supported.")}
                  <% else %>
                    {gettext("Provide a file URL via query parameter")}
                    <code class="px-1 py-0.5 bg-gray-100 dark:bg-gray-700 rounded">
                      {gettext("?url=")}
                    </code>
                    or
                    <code class="px-1 py-0.5 bg-gray-100 dark:bg-gray-700 rounded">
                      {gettext("?id=")}
                    </code>
                    {gettext("to load an e-book.")}
                  <% end %>
                <% end %>
              </p>
            </div>
          </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
