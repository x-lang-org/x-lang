// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd && wasm

module main

import fmt
import simd.archsimd

//x:noinline
function id<T>(mutable x: T) -> T {
    return x
}

function main() {
    let (mutable x, _) = archsimd::load_int16x8_part(([int16]) { 10, 21, 32, 43, 54, 65, 76 })
    let (mutable y, _) = archsimd::load_int16x8_part(([int16]) { 200, 300, 400, 500, 600, 700, 800 })
    let mutable z = x.add(y)
    fmt::println("z =", z.string())
    let mutable m1 = z.equal(z)
    fmt::println("m1 =", m1.to_int16x8().string())
    fmt::println("m1.String() = ", m1.string())
    let mutable i = m1.to_int16x8().neg()
    fmt::println("i =", i.string())
    let mutable i0 = i.shift_all_left(2)
    fmt::println("i0 =", i0.string())
    let mutable i1 = i.shift_all_left(id((2 as uint64)))
    fmt::println("i1 =", i1.string())
    let mutable i2 = i.shift_all_left(id((15 as uint64)))
    fmt::println("i2 =", i2.string())
    let mutable i3 = i2.shift_all_right(id((16 as uint64)))
    fmt::println("i3 =", i3.string())
    let mutable m2 = z.and(i0).equal(i1)
    fmt::println("m2 =", m2.to_int16x8().string())
    let mutable zz = z.if_else(m2, y)
    fmt::printf("zz = %v\n", zz)
    let mutable zl = zz.extend_lo4_to_int32()
    fmt::printf("zl-extended = %v\n", zl)
    let mutable zh = zz.extend_hi4_to_int32()
    fmt::printf("zh-extended = %v\n", zh)
    let mutable w = ([int16])::with_length_and_capacity(7, 7)
    zz.store_part(w)
    fmt::printf("w = %v\n", w)
    fmt::println()
    {
        let mutable j = (0 as uint64)
        while j < 18 {
            fmt::printf("%v.RAL(%d)=%v\n", i, j, i.rotate_all_left(j))
            j += 1
        }
    }
    fmt::println()
    {
        let mutable j_1 = (0 as uint64)
        while j_1 < 18 {
            fmt::printf("%v.RAr(%d)=%v\n", i, j_1, i.rotate_all_right(j_1))
            j_1 += 1
        }
    }
    {
        let mutable a = archsimd::load_int8x16(([int8]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 })
        let mutable i_1 = archsimd::load_int8x16(([int8]) { 0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30 })
        fmt::println(a.lookup_or_zero(i_1))
    }
}
