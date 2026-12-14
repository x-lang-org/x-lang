// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/ascii_test.go
module http2

import testing

export function test_ascii_equal_fold(mutable t: &testing::T) {
    let tests: [struct { name: string, a: string, b: string, want: boolean }] = [struct { name: string, a: string, b: string, want: boolean } { name: "empty", want: true }, struct { name: string, a: string, b: string, want: boolean } {
        name: "simple match",
        a: "CHUNKED",
        b: "chunked",
        want: true,
    }, struct { name: string, a: string, b: string, want: boolean } {
        name: "same string",
        a: "chunked",
        b: "chunked",
        want: true,
    }, struct { name: string, a: string, b: string, want: boolean } {
        name: "Unicode Kelvin symbol",
        a: "chunKed",
        b: "chunked",
        want: false,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let got = ascii_equal_fold(tt.a, tt.b)
                if got != tt.want {
                    t.common.errorf("AsciiEqualFold(%q,%q): got %v want %v", tt.a, tt.b, got, tt.want)
                }
            }
        })
    }
}

export function test_is_ascii_print(mutable t: &testing::T) {
    let tests: [struct { name: string, in: string, want: boolean }] = [
        struct { name: string, in: string, want: boolean } { name: "empty", want: true },
        struct { name: string, in: string, want: boolean } { name: "ASCII low", in: "This is a space: ' '", want: true },
        struct { name: string, in: string, want: boolean } { name: "ASCII high", in: "This is a tilde: '~'", want: true },
        struct { name: string, in: string, want: boolean } { name: "ASCII low non-print", in: "This is a unit separator: \x1F", want: false },
        struct { name: string, in: string, want: boolean } { name: "Ascii high non-print", in: "This is a Delete: \x7F", want: false },
        struct { name: string, in: string, want: boolean } { name: "Unicode letter", in: "Today it's 280K outside: it's freezing!", want: false },
        struct { name: string, in: string, want: boolean } { name: "Unicode emoji", in: "Gophers like 🧀", want: false }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let got = is_ascii_print(tt.in)
                if got != tt.want {
                    t.common.errorf("IsASCIIPrint(%q): got %v want %v", tt.in, got, tt.want)
                }
            }
        })
    }
}
