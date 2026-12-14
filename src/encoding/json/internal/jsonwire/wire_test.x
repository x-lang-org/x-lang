// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonwire/wire_test.go
module jsonwire

import cmp
import slices
import testing
import unicode.utf16
import unicode.utf8

export function test_quote_rune(mutable t: &testing::T) {
    let tests: [struct { in: string, want: string }] = [
        struct { in: string, want: string } { in: "x", want: "'x'" },
        struct { in: string, want: string } { in: "\n", want: "'\\n'" },
        struct { in: string, want: string } { in: "'", want: "'\\''" },
        struct { in: string, want: string } { in: "\xff", want: "'\\xff'" },
        struct { in: string, want: string } { in: "💩", want: "'💩'" },
        struct { in: string, want: string } { in: "💩"[..<1], want: "'\\xf0'" },
        struct { in: string, want: string } { in: "\uffff", want: "'\\uffff'" },
        struct { in: string, want: string } { in: "\U00101234", want: "'\\U00101234'" }
    ]
    for tt in tests {
        let got = quote_rune(tt.in as [byte])
        if got != tt.want {
            t.common.errorf("quoteRune(%q) = %s, want %s", tt.in, got, tt.want)
        }
    }
}

let compare_utf16_testdata = ["", "\r", "1", "f\xfe", "f\xfe\xff", "f\xff", "\u0080", "\u00f6", "\u20ac", "\U0001f600", "\ufb33"]

export function test_compare_utf16(mutable t: &testing::T) {
    for (i, si) in compare_utf16_testdata {
        for (j, sj) in compare_utf16_testdata {
            let got = compare_utf16(si as [byte], sj as [byte])
            let want = cmp::compare(i, j)
            if got != want {
                t.common.errorf("CompareUTF16(%q, %q) = %v, want %v", si, sj, got, want)
            }
        }
    }
}

export function fuzz_compare_utf16(mutable f: &testing::F) {
    for td1 in compare_utf16_testdata {
        for td2 in compare_utf16_testdata {
            f.add(td1 as [byte], td2 as [byte])
        }
    }
    let compare_utf16_simple = function(x: [byte], y: [byte]) -> integer {
        let ux = utf16::encode(x as string as [character])
        let uy = utf16::encode(y as string as [character])
        return slices::compare(ux, uy)
    }
    f.fuzz(function(mutable t: &testing::T, s1: [byte], s2: [byte]) {
        let got = compare_utf16(s1, s2)
        let want = compare_utf16_simple(s1, s2)
        if got != want and utf8::valid(s1) and utf8::valid(s2) {
            t.common.errorf("CompareUTF16(%q, %q) = %v, want %v", s1, s2, got, want)
        }
    })
}

export function test_truncate_pointer(mutable t: &testing::T) {
    let tests: [struct { in: string, want: string }] = [
        struct { in: string, want: string } { in: "hello", want: "hello" },
        struct { in: string, want: string } { in: "/a/b/c", want: "/a/b/c" },
        struct { in: string, want: string } { in: "/a/b/c/d/e/f/g", want: "/a/b/…/f/g" },
        struct { in: string, want: string } { in: "supercalifragilisticexpialidocious", want: "super…cious" },
        struct { in: string, want: string } { in: "/supercalifragilisticexpialidocious/supercalifragilisticexpialidocious", want: "/supe…/…cious" },
        struct { in: string, want: string } { in: "/supercalifragilisticexpialidocious/supercalifragilisticexpialidocious/supercalifragilisticexpialidocious", want: "/supe…/…/…cious" },
        struct { in: string, want: string } { in: "/a/supercalifragilisticexpialidocious/supercalifragilisticexpialidocious", want: "/a/…/…cious" },
        struct { in: string, want: string } { in: "/supercalifragilisticexpialidocious/supercalifragilisticexpialidocious/b", want: "/supe…/…/b" },
        struct { in: string, want: string } { in: "/fizz/buzz/bazz", want: "/fizz/…/bazz" },
        struct { in: string, want: string } { in: "/fizz/buzz/bazz/razz", want: "/fizz/…/razz" },
        struct { in: string, want: string } { in: "/////////////////////////////", want: "/////…/////" },
        struct { in: string, want: string } { in: "/🎄❤️✨/🎁✅😊/🎅🔥⭐", want: "/🎄…/…/…⭐" }
    ]
    for tt in tests {
        let got = truncate_pointer(tt.in, 10)
        if got != tt.want {
            t.common.errorf("TruncatePointer(%q) = %q, want %q", tt.in, got, tt.want)
        }
    }
}
