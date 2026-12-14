// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/match_test.go
module path_test

import fmt
import path as .
import testing

export struct MatchTest {
    pattern: string,
    s: string,
    match: boolean,
    err: Error,
}

let match_tests: [MatchTest] = [
    MatchTest { pattern: "abc", s: "abc", match: true, err: nil },
    MatchTest { pattern: "*", s: "abc", match: true, err: nil },
    MatchTest { pattern: "*c", s: "abc", match: true, err: nil },
    MatchTest { pattern: "a*", s: "a", match: true, err: nil },
    MatchTest { pattern: "a*", s: "abc", match: true, err: nil },
    MatchTest { pattern: "a*", s: "ab/c", match: false, err: nil },
    MatchTest { pattern: "a*/b", s: "abc/b", match: true, err: nil },
    MatchTest { pattern: "a*/b", s: "a/c/b", match: false, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxe/f", match: true, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxexxx/f", match: true, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxe/xxx/f", match: false, err: nil },
    MatchTest { pattern: "a*b*c*d*e*/f", s: "axbxcxdxexxx/fff", match: false, err: nil },
    MatchTest { pattern: "a*b?c*x", s: "abxbbxdbxebxczzx", match: true, err: nil },
    MatchTest { pattern: "a*b?c*x", s: "abxbbxdbxebxczzy", match: false, err: nil },
    MatchTest { pattern: "ab[c]", s: "abc", match: true, err: nil },
    MatchTest { pattern: "ab[b-d]", s: "abc", match: true, err: nil },
    MatchTest { pattern: "ab[e-g]", s: "abc", match: false, err: nil },
    MatchTest { pattern: "ab[^c]", s: "abc", match: false, err: nil },
    MatchTest { pattern: "ab[^b-d]", s: "abc", match: false, err: nil },
    MatchTest { pattern: "ab[^e-g]", s: "abc", match: true, err: nil },
    MatchTest { pattern: "a\\*b", s: "a*b", match: true, err: nil },
    MatchTest { pattern: "a\\*b", s: "ab", match: false, err: nil },
    MatchTest { pattern: "a?b", s: "a☺b", match: true, err: nil },
    MatchTest { pattern: "a[^a]b", s: "a☺b", match: true, err: nil },
    MatchTest { pattern: "a???b", s: "a☺b", match: false, err: nil },
    MatchTest { pattern: "a[^a][^a][^a]b", s: "a☺b", match: false, err: nil },
    MatchTest { pattern: "[a-ζ]*", s: "α", match: true, err: nil },
    MatchTest { pattern: "*[a-ζ]", s: "A", match: false, err: nil },
    MatchTest { pattern: "a?b", s: "a/b", match: false, err: nil },
    MatchTest { pattern: "a*b", s: "a/b", match: false, err: nil },
    MatchTest { pattern: "[\\]a]", s: "]", match: true, err: nil },
    MatchTest { pattern: "[\\-]", s: "-", match: true, err: nil },
    MatchTest { pattern: "[x\\-]", s: "x", match: true, err: nil },
    MatchTest { pattern: "[x\\-]", s: "-", match: true, err: nil },
    MatchTest { pattern: "[x\\-]", s: "z", match: false, err: nil },
    MatchTest { pattern: "[\\-x]", s: "x", match: true, err: nil },
    MatchTest { pattern: "[\\-x]", s: "-", match: true, err: nil },
    MatchTest { pattern: "[\\-x]", s: "a", match: false, err: nil },
    MatchTest { pattern: "[]a]", s: "]", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-]", s: "-", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[x-]", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[x-]", s: "-", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[x-]", s: "z", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-x]", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-x]", s: "-", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[-x]", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "\\", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[a-b-c]", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[^", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "[^bc", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a[", s: "a", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a[", s: "ab", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a[", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "a/b[", s: "x", match: false, err: err_bad_pattern },
    MatchTest { pattern: "*x", s: "xxx", match: true, err: nil }
]

export function test_match(mutable t: &testing::T) {
    for tt in match_tests {
        let (ok, err) = match(tt.pattern, tt.s)
        if ok != tt.match or err != tt.err {
            t.common.errorf("Match(%#q, %#q) = %v, %v want %v, %v", tt.pattern, tt.s, ok, err, tt.match, tt.err)
        }
    }
}

export function benchmark_match(mutable b: &testing::B) {
    for tt in match_tests {
        let name = fmt::sprintf("%q %q", tt.pattern, tt.s)
        b.run(name, function(mutable b: &testing::B) {
            b.report_allocs()
            for _ in 0..<b.n {
                (b_sink, err_sink) = match(tt.pattern, tt.s)
            }
        })
    }
}

let mutable b_sink: boolean = false

let mutable err_sink: Error = nil
