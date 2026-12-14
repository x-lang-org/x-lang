// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteCond_test.go
module ssa

import math
import math.rand
import testing
import unsafe as _

let x64: int64 = math::MAX_INT64 - 2

let x64b: int64 = math::MAX_INT64 - 2

let x64c: int64 = math::MAX_INT64 - 2

let y64: int64 = math::MIN_INT64 + 1

let x32: int32 = math::MAX_INT32 - 2

let x32b: int32 = math::MAX_INT32 - 2

let x32c: int32 = math::MAX_INT32 - 2

let y32: int32 = math::MIN_INT32 + 1

let one64: int64 = 1

let one32: int32 = 1

let v64: int64 = 11

let v64_n: int64 = -11

let v32: int32 = 11

let v32_n: int32 = -11

let uv32: uint32 = 19

let uz: uint8 = 1

//go:linkname cr_tests cmd/compile/internal/ssa.crTests
let cr_tests: [struct { name: string, tf: (&testing::T) -> unit }] = [
    struct { name: string, tf: (&testing::T) -> unit } { name: "AddConst64", tf: test_add_const64 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "AddConst32", tf: test_add_const32 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "AddVar64", tf: test_add_var64 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "AddVar64Cset", tf: test_add_var64_cset },
    struct { name: string, tf: (&testing::T) -> unit } { name: "AddVar32", tf: test_add_var32 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "MAddVar64", tf: test_m_add_var64 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "MAddVar32", tf: test_m_add_var32 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "MSubVar64", tf: test_m_sub_var64 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "MSubVar32", tf: test_m_sub_var32 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "AddShift32", tf: test_add_shift32 },
    struct { name: string, tf: (&testing::T) -> unit } { name: "SubShift32", tf: test_sub_shift32 }
]

//go:linkname cr_benches cmd/compile/internal/ssa.crBenches
let cr_benches: [struct { name: string, bf: (&testing::B) -> unit }] = [struct { name: string, bf: (&testing::B) -> unit } { name: "SoloJump", bf: bench_solo_jump }, struct { name: string, bf: (&testing::B) -> unit } { name: "CombJump", bf: bench_comb_jump }]

//go:linkname test_cond_rewrite cmd/compile/internal/ssa.TestCondRewrite
// Test int32/int64's add/sub/madd/msub operations with boundary values to
// ensure the optimization to 'comparing to zero' expressions of if-statements
// yield expected results.
// 32 rewriting rules are covered. At least two scenarios for "Canonicalize
// the order of arguments to comparisons", which helps with CSE, are covered.
// The tedious if-else structures are necessary to ensure all concerned rules
// and machine code sequences are covered.
// It's for arm64 initially, please see https://github.com/golang/go/issues/38740
export function test_cond_rewrite(mutable t: &testing::T) {
    for test in cr_tests {
        t.run(test.name, test.tf)
    }
}

//go:linkname benchmark_cond_rewrite cmd/compile/internal/ssa.BenchmarkCondRewrite
// Profile the aforementioned optimization from two angles:
// SoloJump: generated branching code has one 'jump', for '<' and '>='
// CombJump: generated branching code has two consecutive 'jump', for '<=' and '>'
// We expect that 'CombJump' is generally on par with the non-optimized code, and
// 'SoloJump' demonstrates some improvement.
// It's for arm64 initially, please see https://github.com/golang/go/issues/38740
export function benchmark_cond_rewrite(mutable b: &testing::B) {
    for bench in cr_benches {
        b.run(bench.name, bench.bf)
    }
}

//go:linkname test_add_const64 cmd/compile/internal/ssa.testAddConst64
// var +/- const
function test_add_const64(mutable t: &testing::T) {
    if x64 + 11 < 0 {
    } else {
        t.errorf("'%#x + 11 < 0' failed", x64)
    }
    if x64 + 13 <= 0 {
    } else {
        t.errorf("'%#x + 13 <= 0' failed", x64)
    }
    if y64 - 11 > 0 {
    } else {
        t.errorf("'%#x - 11 > 0' failed", y64)
    }
    if y64 - 13 >= 0 {
    } else {
        t.errorf("'%#x - 13 >= 0' failed", y64)
    }
    if x64 + 19 > 0 {
        t.errorf("'%#x + 19 > 0' failed", x64)
    }
    if x64 + 23 >= 0 {
        t.errorf("'%#x + 23 >= 0' failed", x64)
    }
    if y64 - 19 < 0 {
        t.errorf("'%#x - 19 < 0' failed", y64)
    }
    if y64 - 23 <= 0 {
        t.errorf("'%#x - 23 <= 0' failed", y64)
    }
}

//go:linkname test_add_const32 cmd/compile/internal/ssa.testAddConst32
// 32-bit var +/- const
function test_add_const32(mutable t: &testing::T) {
    if x32 + 11 < 0 {
    } else {
        t.errorf("'%#x + 11 < 0' failed", x32)
    }
    if x32 + 13 <= 0 {
    } else {
        t.errorf("'%#x + 13 <= 0' failed", x32)
    }
    if y32 - 11 > 0 {
    } else {
        t.errorf("'%#x - 11 > 0' failed", y32)
    }
    if y32 - 13 >= 0 {
    } else {
        t.errorf("'%#x - 13 >= 0' failed", y32)
    }
    if x32 + 19 > 0 {
        t.errorf("'%#x + 19 > 0' failed", x32)
    }
    if x32 + 23 >= 0 {
        t.errorf("'%#x + 23 >= 0' failed", x32)
    }
    if y32 - 19 < 0 {
        t.errorf("'%#x - 19 < 0' failed", y32)
    }
    if y32 - 23 <= 0 {
        t.errorf("'%#x - 23 <= 0' failed", y32)
    }
}

//go:linkname test_add_var64 cmd/compile/internal/ssa.testAddVar64
// var + var
function test_add_var64(mutable t: &testing::T) {
    if x64 + v64 < 0 {
    } else {
        t.errorf("'%#x + %#x < 0' failed", x64, v64)
    }
    if x64 + v64 <= 0 {
    } else {
        t.errorf("'%#x + %#x <= 0' failed", x64, v64)
    }
    if y64 + v64_n > 0 {
    } else {
        t.errorf("'%#x + %#x > 0' failed", y64, v64_n)
    }
    if y64 + v64_n >= 0 {
    } else {
        t.errorf("'%#x + %#x >= 0' failed", y64, v64_n)
    }
    if x64 + v64 > 0 {
        t.errorf("'%#x + %#x > 0' failed", x64, v64)
    }
    if x64 + v64 >= 0 {
        t.errorf("'%#x + %#x >= 0' failed", x64, v64)
    }
    if y64 + v64_n < 0 {
        t.errorf("'%#x + %#x < 0' failed", y64, v64_n)
    }
    if y64 + v64_n <= 0 {
        t.errorf("'%#x + %#x <= 0' failed", y64, v64_n)
    }
}

//go:linkname test_add_var64_cset cmd/compile/internal/ssa.testAddVar64Cset
// var + var, cset
function test_add_var64_cset(mutable t: &testing::T) {
    let mutable a: integer = 0
    if x64 + v64 < 0 {
        a = 1
    }
    if a != 1 {
        t.errorf("'%#x + %#x < 0' failed", x64, v64)
    }
    a = 0
    if y64 + v64_n >= 0 {
        a = 1
    }
    if a != 1 {
        t.errorf("'%#x + %#x >= 0' failed", y64, v64_n)
    }
    a = 1
    if x64 + v64 >= 0 {
        a = 0
    }
    if a == 0 {
        t.errorf("'%#x + %#x >= 0' failed", x64, v64)
    }
    a = 1
    if y64 + v64_n < 0 {
        a = 0
    }
    if a == 0 {
        t.errorf("'%#x + %#x < 0' failed", y64, v64_n)
    }
}

//go:linkname test_add_var32 cmd/compile/internal/ssa.testAddVar32
// 32-bit var+var
function test_add_var32(mutable t: &testing::T) {
    if x32 + v32 < 0 {
    } else {
        t.errorf("'%#x + %#x < 0' failed", x32, v32)
    }
    if x32 + v32 <= 0 {
    } else {
        t.errorf("'%#x + %#x <= 0' failed", x32, v32)
    }
    if y32 + v32_n > 0 {
    } else {
        t.errorf("'%#x + %#x > 0' failed", y32, v32_n)
    }
    if y32 + v32_n >= 0 {
    } else {
        t.errorf("'%#x + %#x >= 0' failed", y32, v32_n)
    }
    if x32 + v32 > 0 {
        t.errorf("'%#x + %#x > 0' failed", x32, v32)
    }
    if x32 + v32 >= 0 {
        t.errorf("'%#x + %#x >= 0' failed", x32, v32)
    }
    if y32 + v32_n < 0 {
        t.errorf("'%#x + %#x < 0' failed", y32, v32_n)
    }
    if y32 + v32_n <= 0 {
        t.errorf("'%#x + %#x <= 0' failed", y32, v32_n)
    }
}

//go:linkname test_m_add_var64 cmd/compile/internal/ssa.testMAddVar64
// multiply-add
function test_m_add_var64(mutable t: &testing::T) {
    if x64 + v64 * one64 < 0 {
    } else {
        t.errorf("'%#x + %#x*1 < 0' failed", x64, v64)
    }
    if x64 + v64 * one64 <= 0 {
    } else {
        t.errorf("'%#x + %#x*1 <= 0' failed", x64, v64)
    }
    if y64 + v64_n * one64 > 0 {
    } else {
        t.errorf("'%#x + %#x*1 > 0' failed", y64, v64_n)
    }
    if y64 + v64_n * one64 >= 0 {
    } else {
        t.errorf("'%#x + %#x*1 >= 0' failed", y64, v64_n)
    }
    if x64 + v64 * one64 > 0 {
        t.errorf("'%#x + %#x*1 > 0' failed", x64, v64)
    }
    if x64 + v64 * one64 >= 0 {
        t.errorf("'%#x + %#x*1 >= 0' failed", x64, v64)
    }
    if y64 + v64_n * one64 < 0 {
        t.errorf("'%#x + %#x*1 < 0' failed", y64, v64_n)
    }
    if y64 + v64_n * one64 <= 0 {
        t.errorf("'%#x + %#x*1 <= 0' failed", y64, v64_n)
    }
}

//go:linkname test_m_add_var32 cmd/compile/internal/ssa.testMAddVar32
// 32-bit multiply-add
function test_m_add_var32(mutable t: &testing::T) {
    if x32 + v32 * one32 < 0 {
    } else {
        t.errorf("'%#x + %#x*1 < 0' failed", x32, v32)
    }
    if x32 + v32 * one32 <= 0 {
    } else {
        t.errorf("'%#x + %#x*1 <= 0' failed", x32, v32)
    }
    if y32 + v32_n * one32 > 0 {
    } else {
        t.errorf("'%#x + %#x*1 > 0' failed", y32, v32_n)
    }
    if y32 + v32_n * one32 >= 0 {
    } else {
        t.errorf("'%#x + %#x*1 >= 0' failed", y32, v32_n)
    }
    if x32 + v32 * one32 > 0 {
        t.errorf("'%#x + %#x*1 > 0' failed", x32, v32)
    }
    if x32 + v32 * one32 >= 0 {
        t.errorf("'%#x + %#x*1 >= 0' failed", x32, v32)
    }
    if y32 + v32_n * one32 < 0 {
        t.errorf("'%#x + %#x*1 < 0' failed", y32, v32_n)
    }
    if y32 + v32_n * one32 <= 0 {
        t.errorf("'%#x + %#x*1 <= 0' failed", y32, v32_n)
    }
}

//go:linkname test_m_sub_var64 cmd/compile/internal/ssa.testMSubVar64
// multiply-sub
function test_m_sub_var64(mutable t: &testing::T) {
    if x64 - v64_n * one64 < 0 {
    } else {
        t.errorf("'%#x - %#x*1 < 0' failed", x64, v64_n)
    }
    if x64 - v64_n * one64 <= 0 {
    } else {
        t.errorf("'%#x - %#x*1 <= 0' failed", x64, v64_n)
    }
    if y64 - v64 * one64 > 0 {
    } else {
        t.errorf("'%#x - %#x*1 > 0' failed", y64, v64)
    }
    if y64 - v64 * one64 >= 0 {
    } else {
        t.errorf("'%#x - %#x*1 >= 0' failed", y64, v64)
    }
    if x64 - v64_n * one64 > 0 {
        t.errorf("'%#x - %#x*1 > 0' failed", x64, v64_n)
    }
    if x64 - v64_n * one64 >= 0 {
        t.errorf("'%#x - %#x*1 >= 0' failed", x64, v64_n)
    }
    if y64 - v64 * one64 < 0 {
        t.errorf("'%#x - %#x*1 < 0' failed", y64, v64)
    }
    if y64 - v64 * one64 <= 0 {
        t.errorf("'%#x - %#x*1 <= 0' failed", y64, v64)
    }
    if x64 - x64b * one64 < 0 {
        t.errorf("'%#x - %#x*1 < 0' failed", x64, x64b)
    }
    if x64 - x64b * one64 >= 0 {
    } else {
        t.errorf("'%#x - %#x*1 >= 0' failed", x64, x64b)
    }
}

//go:linkname test_m_sub_var32 cmd/compile/internal/ssa.testMSubVar32
// 32-bit multiply-sub
function test_m_sub_var32(mutable t: &testing::T) {
    if x32 - v32_n * one32 < 0 {
    } else {
        t.errorf("'%#x - %#x*1 < 0' failed", x32, v32_n)
    }
    if x32 - v32_n * one32 <= 0 {
    } else {
        t.errorf("'%#x - %#x*1 <= 0' failed", x32, v32_n)
    }
    if y32 - v32 * one32 > 0 {
    } else {
        t.errorf("'%#x - %#x*1 > 0' failed", y32, v32)
    }
    if y32 - v32 * one32 >= 0 {
    } else {
        t.errorf("'%#x - %#x*1 >= 0' failed", y32, v32)
    }
    if x32 - v32_n * one32 > 0 {
        t.errorf("'%#x - %#x*1 > 0' failed", x32, v32_n)
    }
    if x32 - v32_n * one32 >= 0 {
        t.errorf("'%#x - %#x*1 >= 0' failed", x32, v32_n)
    }
    if y32 - v32 * one32 < 0 {
        t.errorf("'%#x - %#x*1 < 0' failed", y32, v32)
    }
    if y32 - v32 * one32 <= 0 {
        t.errorf("'%#x - %#x*1 <= 0' failed", y32, v32)
    }
    if x32 - x32b * one32 < 0 {
        t.errorf("'%#x - %#x*1 < 0' failed", x32, x32b)
    }
    if x32 - x32b * one32 >= 0 {
    } else {
        t.errorf("'%#x - %#x*1 >= 0' failed", x32, x32b)
    }
}

//go:linkname test_add_shift32 cmd/compile/internal/ssa.testAddShift32
// 32-bit ADDshift, pick up 1~2 scenarios randomly for each condition
function test_add_shift32(mutable t: &testing::T) {
    if x32 + (v32 << 1) < 0 {
    } else {
        t.errorf("'%#x + %#x<<%#x < 0' failed", x32, v32, 1)
    }
    if x32 + (v32 >> 1) <= 0 {
    } else {
        t.errorf("'%#x + %#x>>%#x <= 0' failed", x32, v32, 1)
    }
    if x32 + ((uv32 >> 1) as int32) > 0 {
        t.errorf("'%#x + int32(%#x>>%#x) > 0' failed", x32, uv32, 1)
    }
    if x32 + (v32 << uz) >= 0 {
        t.errorf("'%#x + %#x<<%#x >= 0' failed", x32, v32, uz)
    }
    if x32 + (v32 >> uz) > 0 {
        t.errorf("'%#x + %#x>>%#x > 0' failed", x32, v32, uz)
    }
    if x32 + ((uv32 >> uz) as int32) < 0 {
    } else {
        t.errorf("'%#x + int32(%#x>>%#x) < 0' failed", x32, uv32, uz)
    }
}

//go:linkname test_sub_shift32 cmd/compile/internal/ssa.testSubShift32
// 32-bit SUBshift, pick up 1~2 scenarios randomly for each condition
function test_sub_shift32(mutable t: &testing::T) {
    if y32 - (v32 << 1) > 0 {
    } else {
        t.errorf("'%#x - %#x<<%#x > 0' failed", y32, v32, 1)
    }
    if y32 - (v32 >> 1) < 0 {
        t.errorf("'%#x - %#x>>%#x < 0' failed", y32, v32, 1)
    }
    if y32 - ((uv32 >> 1) as int32) >= 0 {
    } else {
        t.errorf("'%#x - int32(%#x>>%#x) >= 0' failed", y32, uv32, 1)
    }
    if y32 - (v32 << uz) < 0 {
        t.errorf("'%#x - %#x<<%#x < 0' failed", y32, v32, uz)
    }
    if y32 - (v32 >> uz) >= 0 {
    } else {
        t.errorf("'%#x - %#x>>%#x >= 0' failed", y32, v32, uz)
    }
    if y32 - ((uv32 >> uz) as int32) <= 0 {
        t.errorf("'%#x - int32(%#x>>%#x) <= 0' failed", y32, uv32, uz)
    }
}

let mutable rnd = rand::new(rand::new_source(0))

let mutable sink: int64

//go:linkname bench_solo_jump cmd/compile/internal/ssa.benchSoloJump
function bench_solo_jump(b: &testing::B) {
    let r1 = x64
    let r2 = x64b
    let r3 = x64c
    let r4 = y64
    let mutable d = rnd.int63n(10)
    {
        let mutable i = 0
        while i < b.n {
            if r1 + r2 < 0 {
                d *= 2
                d /= 2
            }
            if r1 + r3 >= 0 {
                d *= 2
                d /= 2
            }
            if r1 + r2 * one64 < 0 {
                d *= 2
                d /= 2
            }
            if r2 + r3 * one64 >= 0 {
                d *= 2
                d /= 2
            }
            if r1 - r2 * v64 >= 0 {
                d *= 2
                d /= 2
            }
            if r3 - r4 * v64 < 0 {
                d *= 2
                d /= 2
            }
            if r1 + 11 < 0 {
                d *= 2
                d /= 2
            }
            if r1 + 13 >= 0 {
                d *= 2
                d /= 2
            }
            if r4 - 17 < 0 {
                d *= 2
                d /= 2
            }
            if r4 - 19 >= 0 {
                d *= 2
                d /= 2
            }
            i += 1
        }
    }
    sink = d
}

//go:linkname bench_comb_jump cmd/compile/internal/ssa.benchCombJump
function bench_comb_jump(b: &testing::B) {
    let r1 = x64
    let r2 = x64b
    let r3 = x64c
    let r4 = y64
    let mutable d = rnd.int63n(10)
    {
        let mutable i = 0
        while i < b.n {
            if r1 + r2 <= 0 {
                d *= 2
                d /= 2
            }
            if r1 + r3 > 0 {
                d *= 2
                d /= 2
            }
            if r1 + r2 * one64 <= 0 {
                d *= 2
                d /= 2
            }
            if r2 + r3 * one64 > 0 {
                d *= 2
                d /= 2
            }
            if r1 - r2 * v64 > 0 {
                d *= 2
                d /= 2
            }
            if r3 - r4 * v64 <= 0 {
                d *= 2
                d /= 2
            }
            if r1 + 11 <= 0 {
                d *= 2
                d /= 2
            }
            if r1 + 13 > 0 {
                d *= 2
                d /= 2
            }
            if r4 - 17 <= 0 {
                d *= 2
                d /= 2
            }
            if r4 - 19 > 0 {
                d *= 2
                d /= 2
            }
            i += 1
        }
    }
    sink = d
}
