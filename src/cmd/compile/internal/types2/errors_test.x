// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/errors_test.go
module types2

import testing

export function test_error(mutable t: &testing::T) {
    let mutable err = Error_ {}
    let mutable want = "no error"
    {
        let got = err.msg()
        if got != want {
            t.common.errorf("empty error: got %q, want %q", got, want)
        }
    }
    want = "foo 42"
    err.addf(nopos, "foo %d", 42)
    {
        let got = err.msg()
        if got != want {
            t.common.errorf("simple error: got %q, want %q", got, want)
        }
    }
    want = "foo 42\n\tbar 43"
    err.addf(nopos, "bar %d", 43)
    {
        let got = err.msg()
        if got != want {
            t.common.errorf("simple error: got %q, want %q", got, want)
        }
    }
}

export function test_strip_annotations(mutable t: &testing::T) {
    for test in [
        struct { in: string, want: string } { in: "", want: "" },
        struct { in: string, want: string } { in: "   ", want: "   " },
        struct { in: string, want: string } { in: "foo", want: "foo" },
        struct { in: string, want: string } { in: "foo₀", want: "foo" },
        struct { in: string, want: string } { in: "foo(T₀)", want: "foo(T)" }
    ] {
        let got = strip_annotations(test.in)
        if got != test.want {
            t.common.errorf("%q: got %q; want %q", test.in, got, test.want)
        }
    }
}
