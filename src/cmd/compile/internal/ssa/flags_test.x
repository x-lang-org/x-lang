// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64

// Translated from go1.27.5 src/cmd/compile/internal/ssa/flags_test.go
module ssa

import runtime
import testing
import unsafe as _

//go:linkname test_add_flags_native cmd/compile/internal/ssa.TestAddFlagsNative
export function test_add_flags_native(mutable t: &testing::T) {
    let numbers: [int64] = [1, 0, -1, 2, -2, (1 << 63) - 1, -1 << 63]
    let mutable coverage = ({FlagConstant: boolean})::new()
    for x in numbers {
        for y in numbers {
            let a = add_flags64(x, y)
            let b = flag_register2flag_constant(asm_add_flags(x, y), false)
            if a != b {
                t.errorf("asmAdd diff: x=%x y=%x got=%s want=%s\n", x, y, a, b)
            }
            coverage[a] = true
        }
    }
    if coverage.length() != 9 {
        t.errorf("coverage too small, got %d want 9", coverage.length())
    }
}

//go:linkname test_sub_flags_native cmd/compile/internal/ssa.TestSubFlagsNative
export function test_sub_flags_native(mutable t: &testing::T) {
    let numbers: [int64] = [1, 0, -1, 2, -2, (1 << 63) - 1, -1 << 63]
    let mutable coverage = ({FlagConstant: boolean})::new()
    for x in numbers {
        for y in numbers {
            let a = sub_flags64(x, y)
            let b = flag_register2flag_constant(asm_sub_flags(x, y), true)
            if a != b {
                t.errorf("asmSub diff: x=%x y=%x got=%s want=%s\n", x, y, a, b)
            }
            coverage[a] = true
        }
    }
    if coverage.length() != 7 {
        t.errorf("coverage too small, got %d want 7", coverage.length())
    }
}

//go:linkname test_and_flags_native cmd/compile/internal/ssa.TestAndFlagsNative
export function test_and_flags_native(mutable t: &testing::T) {
    let numbers: [int64] = [1, 0, -1, 2, -2, (1 << 63) - 1, -1 << 63]
    let mutable coverage = ({FlagConstant: boolean})::new()
    for x in numbers {
        for y in numbers {
            let a = logic_flags64(x & y)
            let b = flag_register2flag_constant(asm_and_flags(x, y), false)
            if a != b {
                t.errorf("asmAnd diff: x=%x y=%x got=%s want=%s\n", x, y, a, b)
            }
            coverage[a] = true
        }
    }
    if coverage.length() != 3 {
        t.errorf("coverage too small, got %d want 3", coverage.length())
    }
}

//go:linkname asm_add_flags cmd/compile/internal/ssa.asmAddFlags
extern function asm_add_flags(x: int64, y: int64) -> integer

//go:linkname asm_sub_flags cmd/compile/internal/ssa.asmSubFlags
extern function asm_sub_flags(x: int64, y: int64) -> integer

//go:linkname asm_and_flags cmd/compile/internal/ssa.asmAndFlags
extern function asm_and_flags(x: int64, y: int64) -> integer

//go:linkname flag_register2flag_constant cmd/compile/internal/ssa.flagRegister2flagConstant
function flag_register2flag_constant(x: integer, sub: boolean) -> FlagConstant {
    let mutable fcb = FlagConstantBuilder {}
    when runtime::GOARCH is {
        "amd64" => {
            fcb.z = (x >> 6) & 1 != 0
            fcb.n = (x >> 7) & 1 != 0
            fcb.c = (x >> 0) & 1 != 0
            if sub {
                fcb.c = not fcb.c
            }
            fcb.v = (x >> 11) & 1 != 0
        }
        "arm64" => {
            fcb.z = (x >> 30) & 1 != 0
            fcb.n = (x >> 31) & 1 != 0
            fcb.c = (x >> 29) & 1 != 0
            fcb.v = (x >> 28) & 1 != 0
        }
        _ => {
            panic("unsupported architecture: " + runtime::GOARCH)
        }
    }
    return fcb.encode()
}
