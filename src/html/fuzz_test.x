// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/html/fuzz_test.x
module html

import testing

export function fuzz_escape_unescape(mutable f: &testing::F) {
    f.fuzz(function(mutable t: &testing::T, v: string) {
        let e = escape_string(v)
        let u = unescape_string(e)
        if u != v {
            t.errorf("EscapeString(%q) = %q, UnescapeString(%q) = %q, want %q", v, e, e, u, v)
        }
        escape_string(unescape_string(v))
    })
}
