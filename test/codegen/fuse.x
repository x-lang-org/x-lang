// asmcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/fuse.x
module codegen

import math

function si1c(c: Channel<int64>) {
    {
        let mutable x = c.receive()
        while x >= 0 and x < 256 {
            x = c.receive()
        }
    }
}

function si2c(c: Channel<int32>) {
    {
        let mutable x = c.receive()
        while x >= 0 and x < 256 {
            x = c.receive()
        }
    }
}

function si3c(c: Channel<int16>) {
    {
        let mutable x = c.receive()
        while x >= 0 and x < 256 {
            x = c.receive()
        }
    }
}

function si4c(c: Channel<int8>) {
    {
        let mutable x = c.receive()
        while x >= 0 and x < 10 {
            x = c.receive()
        }
    }
}

function si5c(c: Channel<int64>) {
    {
        let mutable x = c.receive()
        while x < 256 and x > 4 {
            x = c.receive()
        }
    }
}

function si6c(c: Channel<int32>) {
    {
        let mutable x = c.receive()
        while x > 0 and x <= 256 {
            x = c.receive()
        }
    }
}

function si7c(c: Channel<int16>) {
    {
        let mutable x = c.receive()
        while x >= -10 and x <= 50 {
            x = c.receive()
        }
    }
}

function si8c(c: Channel<int8>) {
    {
        let mutable x = c.receive()
        while x >= -126 and x < 0 {
            x = c.receive()
        }
    }
}

function si1d(c: Channel<int64>) {
    {
        let mutable x = c.receive()
        while x < 0 or x >= 256 {
            x = c.receive()
        }
    }
}

function si2d(c: Channel<int32>) {
    {
        let mutable x = c.receive()
        while x < 0 or x >= 256 {
            x = c.receive()
        }
    }
}

function si3d(c: Channel<int16>) {
    {
        let mutable x = c.receive()
        while x < 0 or x >= 256 {
            x = c.receive()
        }
    }
}

function si4d(c: Channel<int8>) {
    {
        let mutable x = c.receive()
        while x < 0 or x >= 10 {
            x = c.receive()
        }
    }
}

function si5d(c: Channel<int64>) {
    {
        let mutable x = c.receive()
        while x >= 256 or x <= 4 {
            x = c.receive()
        }
    }
}

function si6d(c: Channel<int32>) {
    {
        let mutable x = c.receive()
        while x <= 0 or x > 256 {
            x = c.receive()
        }
    }
}

function si7d(c: Channel<int16>) {
    {
        let mutable x = c.receive()
        while x < -10 or x > 50 {
            x = c.receive()
        }
    }
}

function si8d(c: Channel<int8>) {
    {
        let mutable x = c.receive()
        while x < -126 or x >= 0 {
            x = c.receive()
        }
    }
}

function ui1c(c: Channel<uint64>) {
    {
        let mutable x = c.receive()
        while x < 256 and x > 4 {
            x = c.receive()
        }
    }
}

function ui2c(c: Channel<uint32>) {
    {
        let mutable x = c.receive()
        while x > 0 and x <= 256 {
            x = c.receive()
        }
    }
}

function ui3c(c: Channel<uint16>) {
    {
        let mutable x = c.receive()
        while x >= 10 and x <= 50 {
            x = c.receive()
        }
    }
}

function ui4c(c: Channel<uint8>) {
    {
        let mutable x = c.receive()
        while x >= 126 and x < 128 {
            x = c.receive()
        }
    }
}

function ui1d(c: Channel<uint64>) {
    {
        let mutable x = c.receive()
        while x >= 256 or x <= 4 {
            x = c.receive()
        }
    }
}

function ui2d(c: Channel<uint32>) {
    {
        let mutable x = c.receive()
        while x <= 1 or x > 256 {
            x = c.receive()
        }
    }
}

function ui3d(c: Channel<uint16>) {
    {
        let mutable x = c.receive()
        while x < 10 or x > 50 {
            x = c.receive()
        }
    }
}

function ui4d(c: Channel<uint8>) {
    {
        let mutable x = c.receive()
        while x < 126 or x >= 128 {
            x = c.receive()
        }
    }
}

function sisbc64(c: Channel<int64>) {
    {
        let mutable x = c.receive()
        while x != 4 and x != 6 {
            x = c.receive()
        }
    }
}

function sisbc32(c: Channel<int32>) {
    {
        let mutable x = c.receive()
        while x != -1 and x != -5 {
            x = c.receive()
        }
    }
}

function sisbc16(c: Channel<int16>) {
    {
        let mutable x = c.receive()
        while x != 16 and x != 48 {
            x = c.receive()
        }
    }
}

function sisbc8(c: Channel<int8>) {
    {
        let mutable x = c.receive()
        while x != -15 and x != -31 {
            x = c.receive()
        }
    }
}

function uisbc64(c: Channel<uint64>) {
    {
        let mutable x = c.receive()
        while x != 1 and x != 5 {
            x = c.receive()
        }
    }
}

function uisbc32(c: Channel<uint32>) {
    {
        let mutable x = c.receive()
        while x != 2 and x != 6 {
            x = c.receive()
        }
    }
}

function uisbc16(c: Channel<uint16>) {
    {
        let mutable x = c.receive()
        while x != 16 and x != 48 {
            x = c.receive()
        }
    }
}

function uisbc8(c: Channel<uint8>) {
    {
        let mutable x = c.receive()
        while x != 64 and x != 0 {
            x = c.receive()
        }
    }
}

function sisbd64(c: Channel<int64>) {
    {
        let mutable x = c.receive()
        while x == 4 or x == 6 {
            x = c.receive()
        }
    }
}

function sisbd32(c: Channel<int32>) {
    {
        let mutable x = c.receive()
        while x == -1 or x == -5 {
            x = c.receive()
        }
    }
}

function sisbd16(c: Channel<int16>) {
    {
        let mutable x = c.receive()
        while x == 16 or x == 48 {
            x = c.receive()
        }
    }
}

function sisbd8(c: Channel<int8>) {
    {
        let mutable x = c.receive()
        while x == -15 or x == -31 {
            x = c.receive()
        }
    }
}

function uisbd64(c: Channel<uint64>) {
    {
        let mutable x = c.receive()
        while x == 1 or x == 5 {
            x = c.receive()
        }
    }
}

function uisbd32(c: Channel<uint32>) {
    {
        let mutable x = c.receive()
        while x == 2 or x == 6 {
            x = c.receive()
        }
    }
}

function uisbd16(c: Channel<uint16>) {
    {
        let mutable x = c.receive()
        while x == 16 or x == 48 {
            x = c.receive()
        }
    }
}

function uisbd8(c: Channel<uint8>) {
    {
        let mutable x = c.receive()
        while x == 64 or x == 0 {
            x = c.receive()
        }
    }
}

function f64_nan_or_pos_inf(c: Channel<float>) {
    {
        let mutable x = c.receive()
        while math::is_nan(x) or math::is_inf(x, 1) {
            x = c.receive()
        }
    }
}

function f64_nan_or_neg_inf(c: Channel<float>) {
    {
        let mutable x = c.receive()
        while math::is_nan(x) or math::is_inf(x, -1) {
            x = c.receive()
        }
    }
}

function f64_nan_or_lt_one(c: Channel<float>) {
    {
        let mutable x = c.receive()
        while math::is_nan(x) or x < 1 {
            x = c.receive()
        }
    }
}

function f64_nan_or_lte_one(c: Channel<float>) {
    {
        let mutable x = c.receive()
        while x <= 1 or math::is_nan(x) {
            x = c.receive()
        }
    }
}

function f64_nan_or_gt_one(c: Channel<float>) {
    {
        let mutable x = c.receive()
        while math::is_nan(x) or x > 1 {
            x = c.receive()
        }
    }
}

function f64_nan_or_gte_one(c: Channel<float>) {
    {
        let mutable x = c.receive()
        while x >= 1 or math::is_nan(x) {
            x = c.receive()
        }
    }
}

function f32_nan_or_lt_one(c: Channel<float32>) {
    {
        let mutable x = c.receive()
        while x < 1 or x != x {
            x = c.receive()
        }
    }
}

function f32_nan_or_lte_one(c: Channel<float32>) {
    {
        let mutable x = c.receive()
        while x != x or x <= 1 {
            x = c.receive()
        }
    }
}

function f32_nan_or_gt_one(c: Channel<float32>) {
    {
        let mutable x = c.receive()
        while x > 1 or x != x {
            x = c.receive()
        }
    }
}

function f32_nan_or_gte_one(c: Channel<float32>) {
    {
        let mutable x = c.receive()
        while x != x or x >= 1 {
            x = c.receive()
        }
    }
}

function gte4(x: uint64) -> boolean {
    return x >= 4
}

function lt20(x: uint64) -> boolean {
    return x < 20
}

function issue74915(c: Channel<uint64>) {
    {
        let mutable x = c.receive()
        while gte4(x) and lt20(x) {
            x = c.receive()
        }
    }
}
