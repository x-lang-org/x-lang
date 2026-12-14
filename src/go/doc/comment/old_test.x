// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These tests are carried forward from the old go/doc implementation.

// Translated from go1.27.5 src/go/doc/comment/old_test.go
module comment

import testing

let old_heading_tests: [struct { line: string, ok: boolean }] = [
    struct { line: string, ok: boolean } { line: "Section", ok: true },
    struct { line: string, ok: boolean } { line: "A typical usage", ok: true },
    struct { line: string, ok: boolean } { line: "ΔΛΞ is Greek", ok: true },
    struct { line: string, ok: boolean } { line: "Foo 42", ok: true },
    struct { line: string, ok: boolean } { line: "", ok: false },
    struct { line: string, ok: boolean } { line: "section", ok: false },
    struct { line: string, ok: boolean } { line: "A typical usage:", ok: false },
    struct { line: string, ok: boolean } { line: "This code:", ok: false },
    struct { line: string, ok: boolean } { line: "δ is Greek", ok: false },
    struct { line: string, ok: boolean } { line: "Foo §", ok: false },
    struct { line: string, ok: boolean } { line: "Fermat's Last Sentence", ok: true },
    struct { line: string, ok: boolean } { line: "Fermat's", ok: true },
    struct { line: string, ok: boolean } { line: "'sX", ok: false },
    struct { line: string, ok: boolean } { line: "Ted 'Too' Bar", ok: false },
    struct { line: string, ok: boolean } { line: "Use n+m", ok: false },
    struct { line: string, ok: boolean } { line: "Scanning:", ok: false },
    struct { line: string, ok: boolean } { line: "N:M", ok: false }
]

export function test_is_old_heading(mutable t: &testing::T) {
    for tt in old_heading_tests {
        if is_old_heading(tt.line, ["Text.", "", tt.line, "", "Text."], 2) != tt.ok {
            t.common.errorf("isOldHeading(%q) = %v, want %v", tt.line, not tt.ok, tt.ok)
        }
    }
}

let auto_url_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "", out: "" },
    struct { in: string, out: string } { in: "http://[::1]:8080/foo.txt", out: "http://[::1]:8080/foo.txt" },
    struct { in: string, out: string } { in: "https://www.google.com) after", out: "https://www.google.com" },
    struct { in: string, out: string } { in: "https://www.google.com:30/x/y/z:b::c. After", out: "https://www.google.com:30/x/y/z:b::c" },
    struct { in: string, out: string } { in: "http://www.google.com/path/:;!-/?query=%34b#093124", out: "http://www.google.com/path/:;!-/?query=%34b#093124" },
    struct { in: string, out: string } { in: "http://www.google.com/path/:;!-/?query=%34bar#093124", out: "http://www.google.com/path/:;!-/?query=%34bar#093124" },
    struct { in: string, out: string } { in: "http://www.google.com/index.html! After", out: "http://www.google.com/index.html" },
    struct { in: string, out: string } { in: "http://www.google.com/", out: "http://www.google.com/" },
    struct { in: string, out: string } { in: "https://www.google.com/", out: "https://www.google.com/" },
    struct { in: string, out: string } { in: "http://www.google.com/path.", out: "http://www.google.com/path" },
    struct { in: string, out: string } { in: "http://en.wikipedia.org/wiki/Camellia_(cipher)", out: "http://en.wikipedia.org/wiki/Camellia_(cipher)" },
    struct { in: string, out: string } { in: "http://www.google.com/)", out: "http://www.google.com/" },
    struct { in: string, out: string } { in: "http://gmail.com)", out: "http://gmail.com" },
    struct { in: string, out: string } { in: "http://gmail.com))", out: "http://gmail.com" },
    struct { in: string, out: string } { in: "http://gmail.com ((http://gmail.com)) ()", out: "http://gmail.com" },
    struct { in: string, out: string } { in: "http://example.com/ quux!", out: "http://example.com/" },
    struct { in: string, out: string } { in: "http://example.com/%2f/ /world.", out: "http://example.com/%2f/" },
    struct { in: string, out: string } { in: "http: ipsum //host/path", out: "" },
    struct { in: string, out: string } { in: "javascript://is/not/linked", out: "" },
    struct { in: string, out: string } { in: "http://foo", out: "http://foo" },
    struct { in: string, out: string } { in: "https://www.example.com/person/][Person Name]]", out: "https://www.example.com/person/" },
    struct { in: string, out: string } { in: "http://golang.org/)", out: "http://golang.org/" },
    struct { in: string, out: string } { in: "http://golang.org/hello())", out: "http://golang.org/hello()" },
    struct { in: string, out: string } { in: "http://git.qemu.org/?p=qemu.git;a=blob;f=qapi-schema.json;hb=HEAD", out: "http://git.qemu.org/?p=qemu.git;a=blob;f=qapi-schema.json;hb=HEAD" },
    struct { in: string, out: string } { in: "https://foo.bar/bal/x(])", out: "https://foo.bar/bal/x" },
    struct { in: string, out: string } { in: "http://bar(])", out: "http://bar" }
]

export function test_auto_url(mutable t: &testing::T) {
    for tt in auto_url_tests {
        let (url, ok) = auto_url(tt.in)
        if url != tt.out or ok != (tt.out != "") {
            t.common.errorf("autoURL(%q) = %q, %v, want %q, %v", tt.in, url, ok, tt.out, tt.out != "")
        }
    }
}
