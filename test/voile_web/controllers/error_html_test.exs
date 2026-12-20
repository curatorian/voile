defmodule VoileWeb.ErrorHTMLTest do
  use VoileWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template

  # The error pages render through the public layout, so their exact text
  # depends on the active locale — assert on either language variant.
  test "renders 404.html" do
    html = render_to_string(VoileWeb.ErrorHTML, "404", "html", [])

    assert html =~ "Page not found" or html =~ "Halaman tidak ditemukan"
  end

  test "renders 500.html" do
    html = render_to_string(VoileWeb.ErrorHTML, "500", "html", [])

    assert html =~ "Something went wrong" or html =~ "Terjadi kesalahan"
  end
end
