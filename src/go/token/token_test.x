// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/token_test.go
module token

import testing

export function test_is_identifier(mutable t: &testing::T) {
    let tests: [struct { name: string, in: string, want: boolean }] = [
        struct { name: string, in: string, want: boolean } { name: "Empty", in: "", want: false },
        struct { name: string, in: string, want: boolean } { name: "Space", in: " ", want: false },
        struct { name: string, in: string, want: boolean } { name: "SpaceSuffix", in: "foo ", want: false },
        struct { name: string, in: string, want: boolean } { name: "Number", in: "123", want: false },
        struct { name: string, in: string, want: boolean } { name: "Keyword", in: "func", want: false },
        struct { name: string, in: string, want: boolean } { name: "LettersASCII", in: "foo", want: true },
        struct { name: string, in: string, want: boolean } { name: "MixedASCII", in: "_bar123", want: true },
        struct { name: string, in: string, want: boolean } { name: "UppercaseKeyword", in: "Func", want: true },
        struct { name: string, in: string, want: boolean } { name: "LettersUnicode", in: "fóö", want: true }
    ]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            {
                let got = is_identifier(test.in)
                if got != test.want {
                    t.common.fatalf("IsIdentifier(%q) = %t, want %v", test.in, got, test.want)
                }
            }
        })
    }
}
