defmodule VoileWeb.Plugs.APIAuthorization do
  import Plug.Conn
  import Phoenix.Controller

  def init(opts), do: opts

  def call(conn, opts) do
    required_scope =
      case Keyword.fetch(opts, :scope) do
        {:ok, scope} -> scope
        :error -> infer_required_scope(conn)
      end

    # Bearer header only: tokens in query parameters leak into access logs
    # (structured JSON logging ships to Google Cloud Logging/OpenObserve),
    # browser history, and Referer headers (SEC-08).
    case get_token_from_header(conn) do
      nil -> unauthorized(conn)
      token -> verify_token(conn, token, required_scope)
    end
  end

  @doc """
  Derives the scope a request must hold from its method and path.

  The `/api/v1` surface follows REST semantics: GET requires `read`,
  POST/PUT/PATCH require `write`, DELETE requires `delete`. Two areas are
  special-cased because they exceed plain resource access:

    * `/api/v1/tokens` — managing API tokens (including minting more
      privileged ones) requires the `admin` scope;
    * `/api/v1/users` — member PII requires the dedicated `users:read` /
      `users:write` scopes, not the generic `read`.

  A token holding the `admin` scope always passes (see
  `UserApiToken.has_scope?/2`). This inference is centralized in the plug so a
  newly added resource cannot silently skip scope enforcement by forgetting to
  pass an option; route-specific needs can still override it with
  `plug APIAuthorization, scope: "..."`.
  """
  def infer_required_scope(conn) do
    case conn.path_info do
      ["api", "v1" | rest] -> infer_api_v1_scope(rest, conn.method)
      _ -> nil
    end
  end

  defp infer_api_v1_scope(["tokens" | _rest], _method), do: "admin"
  defp infer_api_v1_scope(["users" | _rest], method), do: users_scope(method)

  defp infer_api_v1_scope(_rest, method) do
    case method do
      m when m in ["GET", "HEAD"] -> "read"
      m when m in ["POST", "PUT", "PATCH"] -> "write"
      "DELETE" -> "delete"
      _ -> nil
    end
  end

  defp users_scope("GET"), do: "users:read"
  defp users_scope("HEAD"), do: "users:read"
  defp users_scope(_), do: "users:write"

  defp get_token_from_header(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> token
      _ -> nil
    end
  end

  defp verify_token(conn, token, required_scope) do
    ip_address = get_ip_address(conn)

    case Voile.Schema.System.verify_api_token(token, ip_address: ip_address) do
      {:ok, user, api_token} ->
        if scope_authorized?(api_token, required_scope) do
          conn
          |> assign(:current_user, user)
          |> assign(:current_user_id, user.id)
          |> assign(:api_token, api_token)
        else
          forbidden(conn)
        end

      {:error, :invalid_token} ->
        unauthorized(conn)

      {:error, :ip_not_allowed} ->
        forbidden(conn, "IP address not allowed")
    end
  end

  defp scope_authorized?(_token, nil), do: true

  defp scope_authorized?(token, required_scope) do
    Voile.Schema.System.UserApiToken.has_scope?(token, required_scope)
  end

  defp get_ip_address(conn) do
    # Use conn.remote_ip, which reflects the actual peer that connected to the
    # server. Phoenix/Bandit already applies trusted-proxy handling, so this
    # cannot be spoofed by a client-supplied X-Forwarded-For header. Trusting
    # the raw header allowed bypassing API-token IP allow-lists.
    conn.remote_ip |> :inet.ntoa() |> to_string()
  end

  defp unauthorized(conn, message \\ "Unauthorized access") do
    conn
    |> put_status(:forbidden)
    |> put_view(json: VoileWeb.API.ErrorJSON)
    |> render(:"401", %{message: message, code: 401})
    |> halt()
  end

  defp forbidden(conn, message \\ "Forbidden access") do
    conn
    |> put_status(:forbidden)
    |> put_view(json: VoileWeb.API.ErrorJSON)
    |> render(:"403", %{message: message, code: 403})
    |> halt()
  end
end
