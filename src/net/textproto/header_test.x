// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/header_test.go
module textproto

import testing

struct CanonicalHeaderKeyTest {
    in: string,
    out: string,
}

let canonical_header_key_tests: [CanonicalHeaderKeyTest] = [
    CanonicalHeaderKeyTest { in: "a-b-c", out: "A-B-C" },
    CanonicalHeaderKeyTest { in: "a-1-c", out: "A-1-C" },
    CanonicalHeaderKeyTest { in: "User-Agent", out: "User-Agent" },
    CanonicalHeaderKeyTest { in: "uSER-aGENT", out: "User-Agent" },
    CanonicalHeaderKeyTest { in: "user-agent", out: "User-Agent" },
    CanonicalHeaderKeyTest { in: "USER-AGENT", out: "User-Agent" },
    CanonicalHeaderKeyTest { in: "foo-bar_baz", out: "Foo-Bar_baz" },
    CanonicalHeaderKeyTest { in: "foo-bar$baz", out: "Foo-Bar$baz" },
    CanonicalHeaderKeyTest { in: "foo-bar~baz", out: "Foo-Bar~baz" },
    CanonicalHeaderKeyTest { in: "foo-bar*baz", out: "Foo-Bar*baz" },
    CanonicalHeaderKeyTest { in: "üser-agenT", out: "üser-agenT" },
    CanonicalHeaderKeyTest { in: "a B", out: "a B" },
    CanonicalHeaderKeyTest { in: "C Ontent-Transfer-Encoding", out: "C Ontent-Transfer-Encoding" },
    CanonicalHeaderKeyTest { in: "foo bar", out: "foo bar" }
]

export function test_canonical_mime_header_key(mutable t: &testing::T) {
    for tt in canonical_header_key_tests {
        {
            let s = canonical_mime_header_key(tt.in)
            if s != tt.out {
                t.common.errorf("CanonicalMIMEHeaderKey(%q) = %q, want %q", tt.in, s, tt.out)
            }
        }
    }
}

// Issue #34799 add a Header method to get multiple values []string, with canonicalized key
export function test_mime_header_multiple_values(mutable t: &testing::T) {
    let test_header = { "Set-Cookie": ["cookie 1", "cookie 2"] }
    let values = test_header.values("set-cookie")
    let n = values.length()
    if n != 2 {
        t.common.errorf("count: %d; want 2", n)
    }
}
