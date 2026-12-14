// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atob_test.go
module strconv_test

import bytes
import internal.strconv as .
import testing

struct AtobTest {
    in: string,
    out: boolean,
    err: Error,
}

let atobtests: [AtobTest] = [
    AtobTest { in: "", out: false, err: ERR_SYNTAX },
    AtobTest { in: "asdf", out: false, err: ERR_SYNTAX },
    AtobTest { in: "0", out: false, err: nil }, AtobTest { in: "f", out: false, err: nil },
    AtobTest { in: "F", out: false, err: nil }, AtobTest { in: "FALSE", out: false, err: nil },
    AtobTest { in: "false", out: false, err: nil },
    AtobTest { in: "False", out: false, err: nil }, AtobTest { in: "1", out: true, err: nil },
    AtobTest { in: "t", out: true, err: nil }, AtobTest { in: "T", out: true, err: nil },
    AtobTest { in: "TRUE", out: true, err: nil }, AtobTest { in: "true", out: true, err: nil },
    AtobTest { in: "True", out: true, err: nil }
]

export function test_parse_bool(mutable t: &testing::T) {
    for test in atobtests {
        let (b, e) = parse_bool(test.in)
        if b != test.out or e != test.err {
            t.common.errorf("ParseBool(%s) = %v, %v, want %v, %v", test.in, b, e, test.out, test.err)
        }
    }
}

let bool_string = { true: "true", false: "false" }

export function test_format_bool(mutable t: &testing::T) {
    for (b, s) in bool_string {
        {
            let f = format_bool(b)
            if f != s {
                t.common.errorf("FormatBool(%v) = %q; want %q", b, f, s)
            }
        }
    }
}

struct AppendBoolTest {
    b: boolean,
    in: [byte],
    out: [byte],
}

let append_bool_tests: [AppendBoolTest] = [AppendBoolTest { b: true, in: "foo " as [byte], out: "foo true" as [byte] }, AppendBoolTest { b: false, in: "foo " as [byte], out: "foo false" as [byte] }]

export function test_append_bool(mutable t: &testing::T) {
    for test in append_bool_tests {
        let b = append_bool(test.in, test.b)
        if not bytes::equal(b, test.out) {
            t.common.errorf("AppendBool(%q, %v) = %q; want %q", test.in, test.b, b, test.out)
        }
    }
}
