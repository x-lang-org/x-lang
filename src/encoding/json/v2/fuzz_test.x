// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/fuzz_test.go
module json

import bytes
import testing

export function fuzz_equal_fold(mutable f: &testing::F) {
    for tt in equal_fold_testdata {
        f.add(tt.in1 as [byte], tt.in2 as [byte])
    }
    let equal_fold_simple = function(x: [byte], y: [byte]) -> boolean {
        let strip = function(b: [byte]) -> [byte] {
            return bytes::map(function(r: character) -> character {
                if r == '_' or r == '-' {
                    return -1
                }
                return r
            }, b)
        }
        return bytes::equal_fold(strip(x), strip(y))
    }
    f.fuzz(function(mutable t: &testing::T, s1: [byte], s2: [byte]) {
        let got = equal_fold(s1, s2)
        let want = equal_fold_simple(s1, s2)
        if got != want {
            t.common.errorf("equalFold(%q, %q) = %v, want %v", s1, s2, got, want)
        }
    })
}
