# HTML Sanitization Reference

The project renders admin-authored rich text (e.g. clearance-letter
`body_text` / `closing_text`) with `Phoenix.HTML.raw/1`. Raw HTML bypasses
HEEx escaping, so it is an XSS vector — every such render **must** go through
the project's own allowlist-based sanitizer.

!!! warning
    Never call `Phoenix.HTML.raw/1` on unsanitized HTML. Always wrap it:

    ```elixir
    {Phoenix.HTML.raw(Voile.Utils.HtmlSanitize.sanitize(@settings["body_text"]))}
    ```

## The sanitizer

Module: [`lib/voile/utils/html_sanitize.ex`](https://github.com/curatorian/voile/blob/main/lib/voile/utils/html_sanitize.ex) (`Voile.Utils.HtmlSanitize`)

It replaced the unmaintained `html_sanitize_ex` dependency in v0.1.57 and is
built on Floki (parse → allowlist walk → re-serialize).

Behavior:

| Input | Result |
|-------|--------|
| Allowlisted tags (p, headings, lists, tables, links, images, inline formatting) | kept |
| Disallowed tags (e.g. `section`, `form`, `button`) | unwrapped — text content kept |
| Dangerous containers (`script`, `style`, `iframe`, `object`, `embed`, `svg`, `noscript`, `template`, `head`) | removed **with** their content |
| Disallowed attributes (`style`, `class`, `id`, event handlers, ...) | stripped |
| `href`/`src`/`cite` URLs | only `http`, `https`, `mailto`, `tel`, `ftp` schemes and relative URLs pass; `javascript:`, `data:`, `vbscript:` (including mixed-case and control-character evasions like `java&#9;script:`) are stripped |
| Comments | removed |
| `target="_blank"` | attribute dropped; `rel="noopener noreferrer"` added |
| `nil` / non-binary / unparsable input | returns `""` |

## Extending the allowlist

If a feature legitimately needs another tag or attribute:

1. Add it to `@allowed_tags` or `@allowed_attrs` in
   `lib/voile/utils/html_sanitize.ex`.
2. Add a test in `test/voile/utils/html_sanitize_test.exs` covering both the
   allowed case and a hostile variant (e.g. the new attribute carrying
   `javascript:`).
3. Keep the list minimal — every allowlist entry is attack surface.

## Where it is used today

- `lib/voile_web/live/frontend/clearance_letter/show.ex` (public clearance pages)
- `lib/voile_web/live/dashboard/members/clearance/settings.ex` (preview)

Any new feature that renders HTML typed by humans (admins, editors) must
follow the same rule.
