module std.html_test

import std.html
import testing

export function test_html_escape_unescape(t: &testing::T) {
    let raw = `<script attr="a&b">'x'</script>`
    let esc = html::escape_string(raw)
    if esc == raw {
        t.Errorf("escape_string did not escape HTML")
    }
    let u = html::unescape_string(esc)
    if u != raw {
        t.Errorf("roundtrip mismatch: %q != %q", u, raw)
    }
    if html::unescape_string("&amp;&lt;&copy;&#65;&#x42;") != "&<©AB" {
        t.Errorf("entity unescape failed: %q", html::unescape_string("&amp;&lt;&copy;&#65;&#x42;"))
    }
}
