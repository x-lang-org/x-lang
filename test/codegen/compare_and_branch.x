// asmcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/compare_and_branch.x
module codegen

//x:noinline
function dummy() {
}

// Signed 64-bit compare-and-branch.
function si64(x: Channel<int64>, y: Channel<int64>) {
    while x.receive() < y.receive() {
        dummy()
    }
    while x.receive() == y.receive() {
        dummy()
    }
}

// Signed 64-bit compare-and-branch with 8-bit immediate.
function si64x8(do_not_optimize: int64) {
    {
        let mutable i = do_not_optimize
        while i < 128 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = do_not_optimize
        while i > -129 {
            dummy()
            i -= 1
        }
    }
    {
        let mutable i = do_not_optimize
        while i >= 128 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = do_not_optimize
        while i <= -129 {
            dummy()
            i -= 1
        }
    }
}

// Unsigned 64-bit compare-and-branch.
function ui64(x: Channel<uint64>, y: Channel<uint64>) {
    while x.receive() > y.receive() {
        dummy()
    }
    while x.receive() != y.receive() {
        dummy()
    }
}

// Unsigned 64-bit comparison with 8-bit immediate.
function ui64x8() {
    {
        let mutable i = 0 as uint64
        while i < 128 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = 0 as uint64
        while i < 256 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = 257 as uint64
        while i >= 256 {
            dummy()
            i -= 1
        }
    }
    {
        let mutable i = 1024 as uint64
        while i > 0 {
            dummy()
            i -= 1
        }
    }
}

// Signed 32-bit compare-and-branch.
function si32(x: Channel<int32>, y: Channel<int32>) {
    while x.receive() < y.receive() {
        dummy()
    }
    while x.receive() == y.receive() {
        dummy()
    }
}

// Signed 32-bit compare-and-branch with 8-bit immediate.
function si32x8(do_not_optimize: int32) {
    {
        let mutable i = do_not_optimize
        while i < 128 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = do_not_optimize
        while i > -129 {
            dummy()
            i -= 1
        }
    }
    {
        let mutable i = do_not_optimize
        while i >= 128 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = do_not_optimize
        while i <= -129 {
            dummy()
            i -= 1
        }
    }
}

// Unsigned 32-bit compare-and-branch.
function ui32(x: Channel<uint32>, y: Channel<uint32>) {
    while x.receive() > y.receive() {
        dummy()
    }
    while x.receive() != y.receive() {
        dummy()
    }
}

// Unsigned 32-bit comparison with 8-bit immediate.
function ui32x8() {
    {
        let mutable i = 0 as uint32
        while i < 128 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = 0 as uint32
        while i < 256 {
            dummy()
            i += 1
        }
    }
    {
        let mutable i = 257 as uint32
        while i >= 256 {
            dummy()
            i -= 1
        }
    }
    {
        let mutable i = 1024 as uint32
        while i > 0 {
            dummy()
            i -= 1
        }
    }
}

// Signed 64-bit comparison with unsigned 8-bit immediate.
function si64xu8(x: Channel<int64>) {
    while x.receive() == 128 {
        dummy()
    }
    while x.receive() != 255 {
        dummy()
    }
}

// Signed 32-bit comparison with unsigned 8-bit immediate.
function si32xu8(x: Channel<int32>) {
    while x.receive() == 255 {
        dummy()
    }
    while x.receive() != 128 {
        dummy()
    }
}

// Unsigned 64-bit comparison with signed 8-bit immediate.
function ui64xu8(x: Channel<uint64>) {
    while x.receive() == ~(0 as uint64) {
        dummy()
    }
    while x.receive() != ~(127 as uint64) {
        dummy()
    }
}

// Unsigned 32-bit comparison with signed 8-bit immediate.
function ui32xu8(x: Channel<uint32>) {
    while x.receive() == ~(127 as uint32) {
        dummy()
    }
    while x.receive() != ~(0 as uint32) {
        dummy()
    }
}

// Signed 64-bit comparison with 1/-1 to comparison with 0.
function si64x0(x: Channel<int64>) {
    while x.receive() >= 1 {
        dummy()
    }
    while x.receive() < 1 {
        dummy()
    }
    while x.receive() <= -1 {
        dummy()
    }
    while x.receive() > -1 {
        dummy()
    }
}

// Unsigned 64-bit comparison with 1 to comparison with 0.
function ui64x0(x: Channel<uint64>) {
    while x.receive() >= 1 {
        dummy()
    }
    while x.receive() < 1 {
        dummy()
    }
    while 0 < x.receive() {
        dummy()
    }
    while 0 >= x.receive() {
        dummy()
    }
}
