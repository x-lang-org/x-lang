// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/bench_test.go
module test

import fmt
import testing

let mutable globl: int64 = 0

let mutable globl32: int32 = 0

export function benchmark_load_add(b: &testing::B) {
    let x = ([int64])::with_length(1024)
    let y = ([int64])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int64 = 0
            for i in 0..<x.length() {
                s ^= x[i] + y[i]
            }
            globl = s
            i += 1
        }
    }
}

// Added for ppc64 extswsli on power9
export function benchmark_ext_shift(b: &testing::B) {
    let x = ([int32])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int64 = 0
            for i in 0..<x.length() {
                s ^= ((x[i] + 32) as int64) * 8
            }
            globl = s
            i += 1
        }
    }
}

export function benchmark_modify(b: &testing::B) {
    let mutable a = ([int64])::with_length(1024)
    let v = globl
    {
        let mutable i = 0
        while i < b.n {
            for j in 0..<a.length() {
                a[j] += v
            }
            i += 1
        }
    }
}

export function benchmark_mull_imm(b: &testing::B) {
    let x = ([int32])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int32 = 0
            for i in 0..<x.length() {
                s += x[i] * 100
            }
            globl32 = s
            i += 1
        }
    }
}

export function benchmark_const_modify(b: &testing::B) {
    let mutable a = ([int64])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            for j in 0..<a.length() {
                a[j] += 3
            }
            i += 1
        }
    }
}

export function benchmark_bit_set(b: &testing::B) {
    const N = 64 * 8
    let mutable a = ([uint64])::with_length(N / 64)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0 as uint64
                while j < N {
                    a[j / 64] |= 1 << (j % 64)
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_bit_clear(b: &testing::B) {
    const N = 64 * 8
    let mutable a = ([uint64])::with_length(N / 64)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0 as uint64
                while j < N {
                    a[j / 64] &= ~(1 << (j % 64))
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_bit_toggle(b: &testing::B) {
    const N = 64 * 8
    let mutable a = ([uint64])::with_length(N / 64)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0 as uint64
                while j < N {
                    a[j / 64] ^= 1 << (j % 64)
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_bit_set_const(b: &testing::B) {
    const N = 64
    let mutable a = ([uint64])::with_length(N)
    {
        let mutable i = 0
        while i < b.n {
            for j in 0..<a.length() {
                a[j] |= 1 << 37
            }
            i += 1
        }
    }
}

export function benchmark_bit_clear_const(b: &testing::B) {
    const N = 64
    let mutable a = ([uint64])::with_length(N)
    {
        let mutable i = 0
        while i < b.n {
            for j in 0..<a.length() {
                a[j] &= ~((1 << 37) as uint64)
            }
            i += 1
        }
    }
}

export function benchmark_bit_toggle_const(b: &testing::B) {
    const N = 64
    let mutable a = ([uint64])::with_length(N)
    {
        let mutable i = 0
        while i < b.n {
            for j in 0..<a.length() {
                a[j] ^= 1 << 37
            }
            i += 1
        }
    }
}

export function benchmark_mul_neg(b: &testing::B) {
    let x = ([int64])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int64 = 0
            for i in 0..<x.length() {
                s = -x[i] * 11
            }
            globl = s
            i += 1
        }
    }
}

export function benchmark_mul2_neg(b: &testing::B) {
    let x = ([int64])::with_length(1024)
    let y = ([int64])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int64 = 0
            for i in 0..<x.length() {
                s = -x[i] * -y[i]
            }
            globl = s
            i += 1
        }
    }
}

export function benchmark_simplify_neg_mul(mutable b: &testing::B) {
    let x = ([int64])::with_length(1024)
    let y = ([int64])::with_length(1024)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int64 = 0
            for i in 0..<x.length() {
                s = -(-x[i] * y[i])
            }
            globl = s
            i += 1
        }
    }
}

export function benchmark_simplify_neg_div(mutable b: &testing::B) {
    let x = ([int64])::with_length(1024)
    let mutable y = ([int64])::with_length(1024)
    for i in 0..<y.length() {
        y[i] = 42
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable s: int64 = 0
            for i in 0..<x.length() {
                s = -(-x[i] / y[i])
            }
            globl = s
            i += 1
        }
    }
}

let mutable globbool: boolean = false

// contains_right compares strs[i] == str (slice element on left).
//go:noinline
function contains_right(strs: [string], str: string) -> boolean {
    for i in 0..<strs.length() {
        if strs[i] == str {
            return true
        }
    }
    return false
}

// contains_left compares str == strs[i] (parameter on left).
//go:noinline
function contains_left(strs: [string], str: string) -> boolean {
    for i in 0..<strs.length() {
        if str == strs[i] {
            return true
        }
    }
    return false
}

// benchmark_string_eq_param_order tests that the operand order of string
// equality comparisons does not affect performance. See issue #74471.
export function benchmark_string_eq_param_order(mutable b: &testing::B) {
    let strs = [
        "12312312", "abcsdsfw", "abcdefgh", "qereqwre", "gwertdsg", "hellowod", "iamgroot",
        "theiswer", "dg323sdf", "gadsewwe", "g42dg4t3", "4hre2323", "23eg4325", "13234234",
        "32dfgsdg", "23fgre34", "43rerrer", "hh2s2443", "hhwesded", "1swdf23d", "gwcdrwer",
        "bfgwertd", "badgwe3g", "lhoejyop"
    ]
    let target = fmt::sprintf("%s", "notfound")
    b.run("ParamRight", function(mutable b: &testing::B) {
        while b.loop() {
            globbool = contains_right(strs, target)
        }
    })
    b.run("ParamLeft", function(mutable b: &testing::B) {
        while b.loop() {
            globbool = contains_left(strs, target)
        }
    })
}
