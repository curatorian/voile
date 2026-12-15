defmodule VoileWeb.Plugs.AuthThrottle do
  @moduledoc """
  Brute-force throttling for the unauthenticated auth endpoints (SEC-09):
  login, magic-link login, registration, and password-reset flows.

  Keyed by client IP (trusted-proxy aware via `VoileWeb.UserAuth`-style XFF
  handling is NOT applied here — for brute-force throttling the raw peer IP is
  the right key: trusting spoofable headers would let attackers bypass the
  throttle entirely).

  Also usable from LiveViews via `check/2`:

      case AuthThrottle.check("register", ip) do
        :ok -> ...
        {:deny, retry_after_ms} -> ...
      end
  """
  import Plug.Conn
  import Phoenix.Controller
  use Gettext, backend: VoileWeb.Gettext
  require Logger

  @default_limit 10
  @default_scale_ms 60_000

  def init(opts) do
    %{
      action: Keyword.fetch!(opts, :action),
      limit: Keyword.get(opts, :limit, @default_limit),
      scale_ms: Keyword.get(opts, :scale_ms, @default_scale_ms),
      # :redirect = flash + redirect (auth endpoints);
      # :text = plain 429 body (API endpoints like OAI-PMH).
      deny_response: Keyword.get(opts, :deny_response, :redirect),
      redirect_to: Keyword.get(opts, :redirect_to, "/login")
    }
  end

  def call(conn, opts) do
    case check(opts.action, conn.remote_ip, opts.limit, opts.scale_ms) do
      :ok ->
        conn

      {:deny, retry_after_ms} ->
        Logger.warning("Auth throttle hit: #{opts.action} from #{format_ip(conn.remote_ip)}")

        conn
        |> put_resp_header("retry-after", to_string(div(retry_after_ms, 1000) + 1))
        |> deny_response(opts)
        |> halt()
    end
  end

  defp deny_response(conn, %{deny_response: :redirect, redirect_to: to}) do
    conn
    |> put_flash(:error, gettext("Too many attempts. Please wait a minute and try again."))
    |> redirect(to: to)
  end

  defp deny_response(conn, %{deny_response: :text}) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(429, "Rate limit exceeded. Please slow down.")
  end

  @doc """
  Records a hit and returns :ok or {:deny, retry_after_ms}.
  """
  def check(action, ip, limit \\ @default_limit, scale_ms \\ @default_scale_ms) do
    key = "auth:#{action}:#{format_ip(ip)}"

    case Voile.RateLimiter.hit(key, scale_ms, limit) do
      {:allow, _count} -> :ok
      {:deny, retry_after_ms} -> {:deny, retry_after_ms}
    end
  end

  defp format_ip(ip), do: ip |> :inet.ntoa() |> to_string()
end
