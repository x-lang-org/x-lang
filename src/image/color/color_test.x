// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/color/color_test.go
module color

import testing
import testing.quick

export function test_sq_diff(mutable t: &testing::T) {
    let orig = function(x: uint32, y: uint32) -> uint32 {
        let mutable d: uint32 = 0
        if x > y {
            d = (x - y) as uint32
        } else {
            d = (y - x) as uint32
        }
        return (d * d) >> 2
    }
    let test_cases: [uint32] = [0, 1, 2, 0x0fffd, 0x0fffe, 0x0ffff, 0x10000, 0x10001, 0x10002, 0xfffffffd, 0xfffffffe, 0xffffffff]
    for x in test_cases {
        for y in test_cases {
            {
                let got = sq_diff(x, y)
                let want = orig(x, y)
                if got != want {
                    t.common.fatalf("sqDiff(%#x, %#x): got %d, want %d", x, y, got, want)
                }
            }
        }
    }
    {
        let err = quick::check_equal(orig, sq_diff, &quick::Config { max_count_scale: 10 })
        if err != nil {
            t.common.fatal(err)
        }
    }
}
