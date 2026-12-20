defmodule Voile.Utils.HtmlSanitizeTest do
  use ExUnit.Case, async: true

  alias Voile.Utils.HtmlSanitize

  describe "sanitize/1" do
    test "keeps allowlisted formatting tags and text" do
      html = "<p>Hello <b>bold</b> and <i>italic</i><a href=\"https://example.com\">link</a></p>"

      assert HtmlSanitize.sanitize(html) ==
               "<p>Hello <b>bold</b> and <i>italic</i><a href=\"https://example.com\">link</a></p>"
    end

    test "escapes text content" do
      assert HtmlSanitize.sanitize("5 < 10 & 20 > 10") =~ "5 &lt; 10 &amp; 20 &gt; 10"
    end

    test "removes script and style tags with their content" do
      assert HtmlSanitize.sanitize("safe<script>alert(1)</script>text") == "safetext"
      assert HtmlSanitize.sanitize("a<style>body { color: red }</style>b") == "ab"
    end

    test "removes script variants regardless of case and whitespace" do
      assert HtmlSanitize.sanitize("x<SCRIPT>alert(1)</SCRIPT>y") == "xy"
      assert HtmlSanitize.sanitize("x<ScRiPt>alert(1)</sCrIpT>y") == "xy"
    end

    test "removes iframe, object, embed, svg, noscript with content" do
      assert HtmlSanitize.sanitize("a<iframe src=\"https://evil.com\"></iframe>b") == "ab"
      assert HtmlSanitize.sanitize("a<svg onload=alert(1)><circle/></svg>b") == "ab"
      assert HtmlSanitize.sanitize("a<noscript><img src=x onerror=alert(1)></noscript>b") == "ab"
    end

    test "strips event handler attributes" do
      assert HtmlSanitize.sanitize("<p onclick=\"alert(1)\" onmouseover=\"x\">hi</p>") ==
               "<p>hi</p>"

      assert HtmlSanitize.sanitize("<img src=\"https://example.com/i.png\" onerror=\"alert(1)\">") ==
               "<img src=\"https://example.com/i.png\"/>"
    end

    test "rejects javascript: URLs" do
      assert HtmlSanitize.sanitize("<a href=\"javascript:alert(1)\">click</a>") == "<a>click</a>"
      assert HtmlSanitize.sanitize("<a href=\"JAVASCRIPT:alert(1)\">click</a>") == "<a>click</a>"
      assert HtmlSanitize.sanitize("<a href=\"JaVaScRiPt:alert(1)\">click</a>") == "<a>click</a>"
    end

    test "rejects javascript: URLs hidden behind control characters" do
      assert HtmlSanitize.sanitize("<a href=\"java\tscript:alert(1)\">click</a>") ==
               "<a>click</a>"

      assert HtmlSanitize.sanitize("<a href=\"java\nscript:alert(1)\">click</a>") ==
               "<a>click</a>"

      assert HtmlSanitize.sanitize("<a href=\"java&#9;script:alert(1)\">click</a>") ==
               "<a>click</a>"
    end

    test "rejects data: and vbscript: URLs" do
      assert HtmlSanitize.sanitize("<a href=\"data:text/html;base64,PHNjcmlwdD4=\">x</a>") ==
               "<a>x</a>"

      assert HtmlSanitize.sanitize("<img src=\"vbscript:msgbox(1)\">") == "<img/>"
    end

    test "keeps safe relative and https URLs" do
      assert HtmlSanitize.sanitize("<a href=\"/collections\">c</a>") ==
               "<a href=\"/collections\">c</a>"

      assert HtmlSanitize.sanitize("<a href=\"https://example.com/x?y=1\">c</a>") =~
               "href=\"https://example.com/x?y=1\""
    end

    test "drops comments" do
      assert HtmlSanitize.sanitize("a<!-- hidden comment --><img src=x onerror=alert(1)>b") ==
               "a<img src=\"x\"/>b"
    end

    test "unwraps disallowed tags but keeps their text content" do
      assert HtmlSanitize.sanitize("<form><p>keep me</p></form>") == "<p>keep me</p>"
      assert HtmlSanitize.sanitize("<section>plain <b>text</b></section>") == "plain <b>text</b>"
    end

    test "keeps table structure" do
      html = "<table><thead><tr><th>h</th></tr></thead><tbody><tr><td>d</td></tr></tbody></table>"

      assert HtmlSanitize.sanitize(html) == html
    end

    test "drops target=_blank and adds safe rel on external links" do
      html = HtmlSanitize.sanitize("<a href=\"https://example.com\" target=\"_blank\">x</a>")

      refute html =~ "target="
      assert html =~ "rel=\"noopener noreferrer\""
      assert html =~ "href=\"https://example.com\""
    end

    test "handles nil and non-binary input" do
      assert HtmlSanitize.sanitize(nil) == ""
      assert HtmlSanitize.sanitize(:not_html) == ""
    end

    test "returns empty string for unparsable input" do
      assert HtmlSanitize.sanitize("<p") == ""
    end
  end
end
