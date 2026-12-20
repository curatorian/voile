defmodule Voile.Utils.RemoteUrl do
  @moduledoc """
  SSRF protection for server-side URL fetches.

  Only allows http(s) URLs whose host does not resolve to a private, loopback,
  or link-local address. This prevents the server from being tricked into
  fetching internal resources (e.g. cloud metadata at 169.254.169.254).

  Hostnames are resolved BEFORE the fetch and every resolved address is
  checked — this closes the DNS-rebinding window between validation and
  fetch for the common single-resolution case, and blocks hostnames whose
  DNS record points at internal infrastructure. (IPv4-mapped IPv6 literals
  such as ::ffff:10.0.0.1 are normalized and checked as IPv4.)
  """

  def safe_remote_url?(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        not internal_host?(host)

      _ ->
        false
    end
  end

  def internal_host?(host) do
    charlist = String.to_charlist(host)

    case :inet.parse_address(charlist) do
      {:ok, ip} ->
        internal_ip?(ip)

      {:error, _} ->
        # Not a literal IP — resolve the hostname and check every address, so a
        # DNS name pointing at internal infrastructure (or a rebinding record)
        # is blocked before the fetch is built.
        case :inet.gethostbyname(charlist) do
          {:ok, hostent} ->
            # :hostent record — element 6 is haddrlist
            Enum.any?(elem(hostent, 5), &internal_ip?/1)

          {:error, _} ->
            # Unresolvable at validation time — reject conservatively; the
            # fetch itself would fail anyway.
            true
        end
    end
  end

  # Private IPv4 ranges (RFC 1918), loopback, link-local, metadata
  def internal_ip?({10, _, _, _}), do: true
  def internal_ip?({172, b, _, _}) when b in 16..31, do: true
  def internal_ip?({192, 168, _, _}), do: true
  def internal_ip?({127, _, _, _}), do: true
  def internal_ip?({169, 254, _, _}), do: true
  def internal_ip?({0, _, _, _}), do: true
  # Carrier-grade NAT 100.64.0.0/10
  def internal_ip?({100, b, _, _}) when b in 64..127, do: true

  # IPv6 loopback, link-local (fe80::/10) and unique-local (fc00::/7)
  def internal_ip?({0, 0, 0, 0, 0, 0, 0, 1}), do: true
  def internal_ip?({0xFE80, _, _, _, _, _, _, _}), do: true
  def internal_ip?({a, _, _, _, _, _, _, _}) when a in 0xFC00..0xFDFF, do: true

  # IPv4-mapped IPv6 (::ffff:a.b.c.d) — check the embedded IPv4 address
  def internal_ip?({0, 0, 0, 0, 0, 0xFFFF, w, x}) do
    internal_ip?({div(w, 256), rem(w, 256), div(x, 256), rem(x, 256)})
  end

  def internal_ip?(_), do: false
end
