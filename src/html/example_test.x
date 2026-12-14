// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/example_test.go
module html_test

import fmt
import html

export function example_escape_string() {
    const S = "\"Fran & Freddie's Diner\" <tasty@example.com>"
    fmt::println(html::escape_string(S))
}

export function example_unescape_string() {
    const S = "&quot;Fran &amp; Freddie&#39;s Diner&quot; &lt;tasty@example.com&gt;"
    fmt::println(html::unescape_string(S))
}
