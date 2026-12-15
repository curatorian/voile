defmodule VoileWeb.SearchHTML.HighlightTest do
  @moduledoc """
  Regression tests for the SEC-04 fix: `highlight_search_term/2` used to build
  `<mark>` markup from unescaped catalog data rendered via `Phoenix.HTML.raw/1`,
  so markup in collection/item fields (written by staff, CSV/MARC import, or the
  API) executed in every visitor's browser on the public /search pages.
  """
  use ExUnit.Case, async: true

  alias VoileWeb.SearchHTML

  describe "highlight_search_term/2 escapes catalog content" do
    test "escapes markup in the text even when no term is provided" do
      result = SearchHTML.highlight_search_term("<img src=x onerror=alert(1)>", "")

      refute result =~ "<img"
      assert result =~ "&lt;img src=x onerror=alert(1)&gt;"
    end

    test "escapes markup in the text when highlighting a term" do
      result = SearchHTML.highlight_search_term("<script>alert('x')</script>", "script")

      # No executable markup survives — every <, > and quote is escaped, and
      # the term highlight is applied piecewise inside the escaped text.
      refute result =~ "<script>"
      assert result =~ "&lt;"
      assert result =~ "&gt;"
      assert result =~ "&#39;x&#39;"
    end

    test "escapes the matched capture as well" do
      result = SearchHTML.highlight_search_term("Safe <b>bold</b> title", "<b>bold</b>")

      assert result == "Safe <mark class=\"bg-yellow-200\">&lt;b&gt;bold&lt;/b&gt;</mark> title"
    end

    test "escapes attribute-injection payloads inside titles" do
      result =
        SearchHTML.highlight_search_term(
          "Java <img src=x onerror=alert(document.cookie)>",
          "java"
        )

      refute result =~ "<img"
      assert result =~ "&lt;img src=x onerror=alert(document.cookie)&gt;"
      assert result =~ "<mark class=\"bg-yellow-200\">Java</mark>"
    end

    test "keeps ordinary highlighting behaviour for clean text" do
      result = SearchHTML.highlight_search_term("Pemikiran Indonesia", "indonesia")

      assert result == "Pemikiran <mark class=\"bg-yellow-200\">Indonesia</mark>"
    end

    test "handles multiple matches in one string" do
      result = SearchHTML.highlight_search_term("Indonesia dan Indonesia", "indonesia")

      assert result ==
               "<mark class=\"bg-yellow-200\">Indonesia</mark> dan <mark class=\"bg-yellow-200\">Indonesia</mark>"
    end

    test "escapes ampersands that would otherwise form entities" do
      result = SearchHTML.highlight_search_term("R&D Indonesia", "indonesia")

      assert result == "R&amp;D <mark class=\"bg-yellow-200\">Indonesia</mark>"
    end

    test "nil text falls back to an empty escaped string" do
      assert SearchHTML.highlight_search_term(nil, "term") == ""
    end
  end
end
