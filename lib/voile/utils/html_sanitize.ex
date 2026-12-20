defmodule Voile.Utils.HtmlSanitize do
  @moduledoc """
  Allowlist-based HTML sanitizer, used before rendering trusted-author HTML
  (e.g. clearance-letter rich text) with `Phoenix.HTML.raw/1`.

  Replaces `html_sanitize_ex` (unmaintained). Parses with Floki, keeps only
  allowlisted tags and attributes, strips dangerous URLs, and drops comments
  and dangerous containers (script/style/iframe/...) including their content.
  Everything else is stripped but its text content is kept, matching the
  previous `basic_html/1` behavior.
  """

  import Floki, only: [parse_fragment: 1]

  # Text-level formatting and structural tags commonly produced by rich-text
  # editors. Anything not listed here is unwrapped (content kept).
  @allowed_tags ~w(
    a abbr b blockquote br caption cite code col colgroup dd del details dfn
    div dl dt em figcaption figure h1 h2 h3 h4 h5 h6 hr i img ins kbd li
    mark ol p pre q s samp small span strike strong sub sup table tbody td
    tfoot th thead time tr u ul
  )

  # Containers whose CONTENT is also dangerous and must be removed entirely.
  @drop_tags_with_content ~w(script style iframe object embed noscript svg math template head)

  # Attributes allowed per tag. `*_href`/`*_src` values are URL-checked.
  @allowed_attrs %{
    "*" => ~w(title),
    "a" => ~w(href rel),
    "img" => ~w(src alt width height),
    "blockquote" => ~w(cite),
    "td" => ~w(colspan rowspan),
    "th" => ~w(colspan rowspan scope),
    "col" => ~w(span),
    "colgroup" => ~w(span)
  }

  @safe_url_schemes ~w(http https mailto tel ftp)

  @doc """
  Sanitizes an HTML fragment. Accepts a binary; `nil` and non-binaries
  become an empty string.
  """
  def sanitize(html) when is_binary(html) do
    case Floki.parse_fragment(html) do
      {:ok, nodes} ->
        nodes
        |> filter_nodes()
        |> Floki.raw_html()

      {:error, _} ->
        ""
    end
  rescue
    _ -> ""
  end

  def sanitize(_), do: ""

  defp filter_nodes(nodes) when is_list(nodes) do
    Enum.flat_map(nodes, &filter_node/1)
  end

  defp filter_node({tag, attrs, children}) when is_binary(tag) do
    tag = String.downcase(tag)

    cond do
      tag in @drop_tags_with_content ->
        []

      tag in @allowed_tags ->
        [{tag, sanitize_attrs(tag, attrs), filter_nodes(children)}]

      true ->
        # Disallowed tag: unwrap it, keep its (sanitized) children.
        filter_nodes(children)
    end
  end

  defp filter_node(text) when is_binary(text), do: [text]

  # Comments (and any other node shape) are dropped.
  defp filter_node(_), do: []

  defp sanitize_attrs(tag, attrs) do
    allowed = Map.get(@allowed_attrs, tag, []) ++ Map.get(@allowed_attrs, "*", [])

    attrs
    |> Enum.flat_map(fn
      {name, value} when is_binary(name) and is_binary(value) ->
        attr = String.downcase(name)

        cond do
          attr not in allowed ->
            []

          attr in ["href", "src", "cite"] ->
            if safe_url?(value), do: [{attr, value}], else: []

          true ->
            [{attr, value}]
        end

      _ ->
        # Malformed attribute shape — drop it.
        []
    end)
    |> then(fn sanitized ->
      # Make target=_blank links safe if the author set one.
      if tag == "a" and Enum.any?(attrs, &match?({"target", _}, &1)) do
        sanitized ++ [{"rel", "noopener noreferrer"}]
      else
        sanitized
      end
    end)
  end

  # Rejects dangerous URL schemes (javascript:, data:, vbscript:, ...) and
  # sneaky variants that hide the scheme behind whitespace/control characters
  # (e.g. "java\tscript:" — browsers ignore those inside the scheme).
  defp safe_url?(url) do
    url = String.replace(url, ~r/[\x00-\x20\x7F]/, "")

    case URI.parse(url) do
      %URI{scheme: nil, host: nil, path: path} when is_binary(path) ->
        # Relative URL (or fragment/query only) — safe.
        not String.contains?(String.downcase(path), ["javascript:", "data:", "vbscript:"])

      %URI{scheme: scheme} when scheme in @safe_url_schemes ->
        true

      _ ->
        false
    end
  end
end
