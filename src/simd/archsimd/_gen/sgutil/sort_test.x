// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/sgutil/sort_test.go
module sgutil

import testing

export function test_sort(mutable t: &testing::T) {
    let test_cases: [struct { s1: string, s2: string, want: integer }] = [
        struct { s1: string, s2: string, want: integer } { s1: "a1", s2: "a2", want: -1 },
        struct { s1: string, s2: string, want: integer } { s1: "a11a", s2: "a11b", want: -1 },
        struct { s1: string, s2: string, want: integer } { s1: "a01a1", s2: "a1a01", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "a2", s2: "a1", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "a10", s2: "a2", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "a1", s2: "a10", want: -1 },
        struct { s1: string, s2: string, want: integer } { s1: "z11", s2: "z2", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "z2", s2: "z11", want: -1 },
        struct { s1: string, s2: string, want: integer } { s1: "abc", s2: "abd", want: -1 },
        struct { s1: string, s2: string, want: integer } { s1: "123", s2: "45", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "file1", s2: "file1", want: 0 },
        struct { s1: string, s2: string, want: integer } { s1: "file", s2: "file1", want: -1 },
        struct { s1: string, s2: string, want: integer } { s1: "file1", s2: "file", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "a01", s2: "a1", want: 1 },
        struct { s1: string, s2: string, want: integer } { s1: "a1a", s2: "a1b", want: -1 }
    ]
    for tc in test_cases {
        let got = compare_natural(tc.s1, tc.s2)
        let mutable result = "✅"
        if got != tc.want {
            result = "❌"
            t.common.errorf("%s CompareNatural(\"%s\", \"%s\") -> got %2d, want %2d\n", result, tc.s1, tc.s2, got, tc.want)
        } else {
            t.common.logf("%s CompareNatural(\"%s\", \"%s\") -> got %2d, want %2d\n", result, tc.s1, tc.s2, got, tc.want)
        }
    }
}
