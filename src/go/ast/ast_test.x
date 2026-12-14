// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/ast_test.go
module ast

import testing

let comments: [struct { list: [string], text: string }] = [
    struct { list: [string], text: string } { list: ["//"], text: "" },
    struct { list: [string], text: string } { list: ["//   "], text: "" },
    struct { list: [string], text: string } { list: ["//", "//", "//   "], text: "" },
    struct { list: [string], text: string } { list: ["// foo   "], text: "foo\n" },
    struct { list: [string], text: string } { list: ["//", "//", "// foo"], text: "foo\n" },
    struct { list: [string], text: string } { list: ["// foo  bar  "], text: "foo  bar\n" },
    struct { list: [string], text: string } { list: ["// foo", "// bar"], text: "foo\nbar\n" },
    struct { list: [string], text: string } { list: ["// foo", "//", "//", "//", "// bar"], text: "foo\n\nbar\n" },
    struct { list: [string], text: string } { list: ["// foo", "/* bar */"], text: "foo\n bar\n" },
    struct { list: [string], text: string } { list: ["//", "//", "//", "// foo", "//", "//", "//"], text: "foo\n" },
    struct { list: [string], text: string } { list: ["/**/"], text: "" },
    struct { list: [string], text: string } { list: ["/*   */"], text: "" },
    struct { list: [string], text: string } { list: ["/**/", "/**/", "/*   */"], text: "" },
    struct { list: [string], text: string } { list: ["/* Foo   */"], text: " Foo\n" },
    struct { list: [string], text: string } { list: ["/* Foo  Bar  */"], text: " Foo  Bar\n" },
    struct { list: [string], text: string } { list: ["/* Foo*/", "/* Bar*/"], text: " Foo\n Bar\n" },
    struct { list: [string], text: string } { list: ["/* Foo*/", "/**/", "/**/", "/**/", "// Bar"], text: " Foo\n\nBar\n" },
    struct { list: [string], text: string } { list: ["/* Foo*/", "/*\n*/", "//", "/*\n*/", "// Bar"], text: " Foo\n\nBar\n" },
    struct { list: [string], text: string } { list: ["/* Foo*/", "// Bar"], text: " Foo\nBar\n" },
    struct { list: [string], text: string } { list: ["/* Foo\n Bar*/"], text: " Foo\n Bar\n" },
    struct { list: [string], text: string } { list: ["// foo", "//go:noinline", "// bar", "//:baz"], text: "foo\nbar\n:baz\n" },
    struct { list: [string], text: string } { list: ["// foo", "//lint123:ignore", "// bar"], text: "foo\nbar\n" }
]

export function test_comment_text(mutable t: &testing::T) {
    for (i, c) in comments {
        let mutable list = ([&Comment])::with_length(c.list.length())
        for (i, s) in c.list {
            list[i] = &Comment { text: s }
        }
        let text = (&CommentGroup { list: list }).text()
        if text != c.text {
            t.common.errorf("case %d: got %q; expected %q", i, text, c.text)
        }
    }
}

let is_directive_tests: [struct { in: string, ok: boolean }] = [
    struct { in: string, ok: boolean } { in: "abc", ok: false },
    struct { in: string, ok: boolean } { in: "go:inline", ok: true },
    struct { in: string, ok: boolean } { in: "Go:inline", ok: false },
    struct { in: string, ok: boolean } { in: "go:Inline", ok: false },
    struct { in: string, ok: boolean } { in: ":inline", ok: false },
    struct { in: string, ok: boolean } { in: "lint:ignore", ok: true },
    struct { in: string, ok: boolean } { in: "lint:1234", ok: true },
    struct { in: string, ok: boolean } { in: "1234:lint", ok: true },
    struct { in: string, ok: boolean } { in: "go: inline", ok: false },
    struct { in: string, ok: boolean } { in: "go:", ok: false },
    struct { in: string, ok: boolean } { in: "go:*", ok: false },
    struct { in: string, ok: boolean } { in: "go:x*", ok: true },
    struct { in: string, ok: boolean } { in: "export foo", ok: true },
    struct { in: string, ok: boolean } { in: "extern foo", ok: true },
    struct { in: string, ok: boolean } { in: "expert foo", ok: false }
]

export function test_is_directive(mutable t: &testing::T) {
    for tt in is_directive_tests {
        {
            let ok = is_directive(tt.in)
            if ok != tt.ok {
                t.common.errorf("isDirective(%q) = %v, want %v", tt.in, ok, tt.ok)
            }
        }
    }
}
