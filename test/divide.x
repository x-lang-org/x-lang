// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test divide corner cases.

// X 0.0.1 — test/divide.x
module main

import fmt

function f8(x: int8, y: int8, q: int8, r: int8) {
    {
        let t = x / y
        if t != q {
            fmt::printf("%d/%d = %d, want %d\n", x, y, t, q)
            panic("divide")
        }
    }
    {
        let t = x % y
        if t != r {
            fmt::printf("%d%%%d = %d, want %d\n", x, y, t, r)
            panic("divide")
        }
    }
}

function f16(x: int16, y: int16, q: int16, r: int16) {
    {
        let t = x / y
        if t != q {
            fmt::printf("%d/%d = %d, want %d\n", x, y, t, q)
            panic("divide")
        }
    }
    {
        let t = x % y
        if t != r {
            fmt::printf("%d%%%d = %d, want %d\n", x, y, t, r)
            panic("divide")
        }
    }
}

function f32(x: int32, y: int32, q: int32, r: int32) {
    {
        let t = x / y
        if t != q {
            fmt::printf("%d/%d = %d, want %d\n", x, y, t, q)
            panic("divide")
        }
    }
    {
        let t = x % y
        if t != r {
            fmt::printf("%d%%%d = %d, want %d\n", x, y, t, r)
            panic("divide")
        }
    }
}

function f64(x: int64, y: int64, q: int64, r: int64) {
    {
        let t = x / y
        if t != q {
            fmt::printf("%d/%d = %d, want %d\n", x, y, t, q)
            panic("divide")
        }
    }
    {
        let t = x % y
        if t != r {
            fmt::printf("%d%%%d = %d, want %d\n", x, y, t, r)
            panic("divide")
        }
    }
}

function main() {
    f8(-1 << 7, -1, -1 << 7, 0)
    f16(-1 << 15, -1, -1 << 15, 0)
    f32(-1 << 31, -1, -1 << 31, 0)
    f64(-1 << 63, -1, -1 << 63, 0)
}
