// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/memmove_test.go
module runtime_test

import crypto.rand
import encoding.binary
import fmt
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import runtime as .
import sync.atomic
import testing
import unsafe

//go:linkname test_memmove runtime.TestMemmove
export function test_memmove(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    t.parallel()
    let mutable size = 256
    if testing::short() {
        size = 128 + 16
    }
    let mutable src = ([byte])::with_length(size)
    let mutable dst = ([byte])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            src[i] = (128 + (i & 127)) as byte
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < size {
            dst[i] = (i & 127) as byte
            i += 1
        }
    }
    {
        let mutable n = 0
        while n <= size {
            {
                let mutable x = 0
                while x <= size - n {
                    {
                        let mutable y = 0
                        while y <= size - n {
                            dst[y..<y + n].copy_from(src[x..<x + n])
                            {
                                let mutable i = 0
                                while i < y {
                                    if dst[i] != (i & 127) as byte {
                                        t.fatalf("prefix dst[%d] = %d", i, dst[i])
                                    }
                                    i += 1
                                }
                            }
                            {
                                let mutable i = y
                                while i < y + n {
                                    if dst[i] != (128 + ((i - y + x) & 127)) as byte {
                                        t.fatalf("copied dst[%d] = %d", i, dst[i])
                                    }
                                    dst[i] = (i & 127) as byte
                                    i += 1
                                }
                            }
                            {
                                let mutable i = y + n
                                while i < size {
                                    if dst[i] != (i & 127) as byte {
                                        t.fatalf("suffix dst[%d] = %d", i, dst[i])
                                    }
                                    i += 1
                                }
                            }
                            y += 1
                        }
                    }
                    x += 1
                }
            }
            n += 1
        }
    }
}

//go:linkname test_memmove_alias runtime.TestMemmoveAlias
export function test_memmove_alias(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    t.parallel()
    let mutable size = 256
    if testing::short() {
        size = 128 + 16
    }
    let mutable buf = ([byte])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            buf[i] = i as byte
            i += 1
        }
    }
    {
        let mutable n = 0
        while n <= size {
            {
                let mutable x = 0
                while x <= size - n {
                    {
                        let mutable y = 0
                        while y <= size - n {
                            buf[y..<y + n].copy_from(buf[x..<x + n])
                            {
                                let mutable i = 0
                                while i < y {
                                    if buf[i] != i as byte {
                                        t.fatalf("prefix buf[%d] = %d", i, buf[i])
                                    }
                                    i += 1
                                }
                            }
                            {
                                let mutable i = y
                                while i < y + n {
                                    if buf[i] != (i - y + x) as byte {
                                        t.fatalf("copied buf[%d] = %d", i, buf[i])
                                    }
                                    buf[i] = i as byte
                                    i += 1
                                }
                            }
                            {
                                let mutable i = y + n
                                while i < size {
                                    if buf[i] != i as byte {
                                        t.fatalf("suffix buf[%d] = %d", i, buf[i])
                                    }
                                    i += 1
                                }
                            }
                            y += 1
                        }
                    }
                    x += 1
                }
            }
            n += 1
        }
    }
}

//go:linkname test_memmove_large0x180000 runtime.TestMemmoveLarge0x180000
export function test_memmove_large0x180000(mutable t: &testing::T) {
    if testing::short() and testenv::builder() == "" {
        t.skip("-short")
    }
    t.parallel()
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("skipping large memmove test under sanitizers")
    }
    test_size(t, 0x180000)
}

//go:linkname test_memmove_overlap_large0x120000 runtime.TestMemmoveOverlapLarge0x120000
export function test_memmove_overlap_large0x120000(mutable t: &testing::T) {
    if testing::short() and testenv::builder() == "" {
        t.skip("-short")
    }
    t.parallel()
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("skipping large memmove test under sanitizers")
    }
    test_overlap(t, 0x120000)
}

//go:linkname test_size runtime.testSize
function test_size(mutable t: &testing::T, size: integer) {
    let src = ([byte])::with_length(size)
    let dst = ([byte])::with_length(size)
    (_, _) = rand::read(src)
    (_, _) = rand::read(dst)
    let ref = ([byte])::with_length(size)
    copyref(ref, dst)
    {
        let mutable n = size - 50
        while n > 1 {
            {
                let mutable x = 0
                while x <= size - n {
                    {
                        let mutable y = 0
                        while y <= size - n {
                            dst[y..<y + n].copy_from(src[x..<x + n])
                            copyref(ref[y..<y + n], src[x..<x + n])
                            let p = cmpb(dst, ref)
                            if p >= 0 {
                                t.fatalf("Copy failed, copying from src[%d:%d] to dst[%d:%d].\nOffset %d is different, %v != %v", x, x + n, y, y + n, p, dst[p], ref[p])
                            }
                            y = y * 9 + 1
                        }
                    }
                    x = x * 7 + 1
                }
            }
            n >>= 1
        }
    }
}

//go:linkname test_overlap runtime.testOverlap
function test_overlap(mutable t: &testing::T, size: integer) {
    let src = ([byte])::with_length(size)
    let test = ([byte])::with_length(size)
    let ref = ([byte])::with_length(size)
    (_, _) = rand::read(src)
    {
        let mutable n = size - 50
        while n > 1 {
            {
                let mutable x = 0
                while x <= size - n {
                    {
                        let mutable y = 0
                        while y <= size - n {
                            copyref(test, src)
                            copyref(ref, src)
                            test[y..<y + n].copy_from(test[x..<x + n])
                            if y <= x {
                                copyref(ref[y..<y + n], ref[x..<x + n])
                            } else {
                                copybw(ref[y..<y + n], ref[x..<x + n])
                            }
                            let p = cmpb(test, ref)
                            if p >= 0 {
                                t.fatalf("Copy failed, copying from src[%d:%d] to dst[%d:%d].\nOffset %d is different, %v != %v", x, x + n, y, y + n, p, test[p], ref[p])
                            }
                            y = y * 9 + 1
                        }
                    }
                    x = x * 7 + 1
                }
            }
            n >>= 1
        }
    }
}

// Forward copy.
function copyref(mutable dst: [byte], src: [byte]) {
    for (i, v) in src {
        dst[i] = v
    }
}

// Backwards copy
function copybw(mutable dst: [byte], src: [byte]) {
    if src.length() == 0 {
        return
    }
    {
        let mutable i = src.length() - 1
        while i >= 0 {
            dst[i] = src[i]
            i -= 1
        }
    }
}

//go:linkname match_len runtime.matchLen
// Returns offset of difference
function match_len(mutable a: [byte], mutable b: [byte], max: integer) -> integer {
    a = a[..<max]
    b = b[..<max]
    for (i, av) in a {
        if b[i] != av {
            return i
        }
    }
    return max
}

function cmpb(a: [byte], b: [byte]) -> integer {
    let l = match_len(a, b, a.length())
    if l == a.length() {
        return -1
    }
    return l
}

//go:linkname test_memmove_atomicity runtime.TestMemmoveAtomicity
// Ensure that memmove writes pointers atomically, so the GC won't
// observe a partially updated pointer.
export function test_memmove_atomicity(mutable t: &testing::T) {
    if race::ENABLED {
        t.skip("skip under the race detector -- this test is intentionally racy")
    }
    let mutable x: integer = 0
    for backward in [true, false] {
        for n in [3, 4, 5, 6, 7, 8, 9, 10, 15, 25, 49] {
            let sz = (n * ptr_size) as uintptr
            let mutable name = fmt::sprint(sz)
            if backward {
                name += "-backward"
            } else {
                name += "-forward"
            }
            t.run(name, function(mutable t: &testing::T) {
                let s: [&integer; 100] = ([&integer; 100])::zero()
                let mutable src = s[n - 1..<2 * n - 1]
                let mutable dst = s[..<n]
                if backward {
                    (src, dst) = (dst, src)
                }
                for i in 0..<src.length() {
                    src[i] = &x
                }
                dst.clear()
                let mutable ready = atomic::Uint32 {}
                concurrently { function() {
                    let sp = (&src[0]) as unsafe::Pointer
                    let dp = (&dst[0]) as unsafe::Pointer
                    ready.store(1)
                    {
                        let mutable i = 0
                        while i < 10000 {
                            memmove(dp, sp, sz)
                            memclr_no_heap_pointers(dp, sz)
                            i += 1
                        }
                    }
                    ready.store(2)
                }() }
                while ready.load() == 0 {
                    gosched()
                }
                while ready.load() != 2 {
                    for i in 0..<dst.length() {
                        let p = dst[i]
                        if p != nil and p != &x {
                            t.fatalf("got partially updated pointer %p at dst[%d], want either nil or %p", p, i, &x)
                        }
                    }
                }
            })
        }
    }
}

//go:linkname benchmark_sizes runtime.benchmarkSizes
function benchmark_sizes(mutable b: &testing::B, sizes: [integer], fn: (&testing::B, integer) -> unit) {
    for n in sizes {
        b.run(fmt::sprint(n), function(mutable b: &testing::B) {
            b.set_bytes(n as int64)
            fn(b, n)
        })
    }
}

//go:linkname buf_sizes runtime.bufSizes
let buf_sizes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096]

//go:linkname buf_sizes_overlap runtime.bufSizesOverlap
let buf_sizes_overlap = [32, 64, 128, 256, 512, 1024, 2048, 4096]

//go:linkname benchmark_memmove runtime.BenchmarkMemmove
export function benchmark_memmove(b: &testing::B) {
    benchmark_sizes(b, buf_sizes, function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n)
        let y = ([byte])::with_length(n)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x.copy_from(y)
                i += 1
            }
        }
    })
}

//go:linkname benchmark_memmove_overlap runtime.BenchmarkMemmoveOverlap
export function benchmark_memmove_overlap(b: &testing::B) {
    benchmark_sizes(b, buf_sizes_overlap, function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n + 16)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x[16..<n + 16].copy_from(x[..<n])
                i += 1
            }
        }
    })
}

//go:linkname benchmark_memmove_unaligned_dst runtime.BenchmarkMemmoveUnalignedDst
export function benchmark_memmove_unaligned_dst(b: &testing::B) {
    benchmark_sizes(b, buf_sizes, function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n + 1)
        let y = ([byte])::with_length(n)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x[1..].copy_from(y)
                i += 1
            }
        }
    })
}

//go:linkname benchmark_memmove_unaligned_dst_overlap runtime.BenchmarkMemmoveUnalignedDstOverlap
export function benchmark_memmove_unaligned_dst_overlap(b: &testing::B) {
    benchmark_sizes(b, buf_sizes_overlap, function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n + 16)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x[16..<n + 16].copy_from(x[1..<n + 1])
                i += 1
            }
        }
    })
}

//go:linkname benchmark_memmove_unaligned_src runtime.BenchmarkMemmoveUnalignedSrc
export function benchmark_memmove_unaligned_src(b: &testing::B) {
    benchmark_sizes(b, buf_sizes, function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n)
        let y = ([byte])::with_length(n + 1)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x.copy_from(y[1..])
                i += 1
            }
        }
    })
}

//go:linkname benchmark_memmove_unaligned_src_dst runtime.BenchmarkMemmoveUnalignedSrcDst
export function benchmark_memmove_unaligned_src_dst(mutable b: &testing::B) {
    for n in [16, 64, 256, 4096, 65536] {
        let buf = ([byte])::with_length((n + 8) * 2)
        let x = buf[..<buf.length() / 2]
        let y = buf[buf.length() / 2..]
        for off in [0, 1, 4, 7] {
            b.run(fmt::sprint("f_", n, off), function(mutable b: &testing::B) {
                b.set_bytes(n as int64)
                {
                    let mutable i = 0
                    while i < b.n {
                        x[off..<n + off].copy_from(y[off..<n + off])
                        i += 1
                    }
                }
            })
            b.run(fmt::sprint("b_", n, off), function(mutable b: &testing::B) {
                b.set_bytes(n as int64)
                {
                    let mutable i = 0
                    while i < b.n {
                        y[off..<n + off].copy_from(x[off..<n + off])
                        i += 1
                    }
                }
            })
        }
    }
}

//go:linkname benchmark_memmove_unaligned_src_overlap runtime.BenchmarkMemmoveUnalignedSrcOverlap
export function benchmark_memmove_unaligned_src_overlap(b: &testing::B) {
    benchmark_sizes(b, buf_sizes_overlap, function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n + 1)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x[1..<n + 1].copy_from(x[..<n])
                i += 1
            }
        }
    })
}

//go:linkname test_memclr runtime.TestMemclr
export function test_memclr(mutable t: &testing::T) {
    let mutable size = 512
    if testing::short() {
        size = 128 + 16
    }
    let mutable mem = ([byte])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            mem[i] = 0xee
            i += 1
        }
    }
    {
        let mutable n = 0
        while n < size {
            {
                let mutable x = 0
                while x <= size - n {
                    memclr_bytes(mem[x..<x + n])
                    {
                        let mutable i = 0
                        while i < x {
                            if mem[i] != 0xee {
                                t.fatalf("overwrite prefix mem[%d] = %d", i, mem[i])
                            }
                            i += 1
                        }
                    }
                    {
                        let mutable i = x
                        while i < x + n {
                            if mem[i] != 0 {
                                t.fatalf("failed clear mem[%d] = %d", i, mem[i])
                            }
                            mem[i] = 0xee
                            i += 1
                        }
                    }
                    {
                        let mutable i = x + n
                        while i < size {
                            if mem[i] != 0xee {
                                t.fatalf("overwrite suffix mem[%d] = %d", i, mem[i])
                            }
                            i += 1
                        }
                    }
                    x += 1
                }
            }
            n += 1
        }
    }
}

//go:linkname benchmark_memclr runtime.BenchmarkMemclr
export function benchmark_memclr(mutable b: &testing::B) {
    for n in [5, 16, 64, 256, 4096, 65536] {
        let x = ([byte])::with_length(n)
        b.run(fmt::sprint(n), function(mutable b: &testing::B) {
            b.set_bytes(n as int64)
            {
                let mutable i = 0
                while i < b.n {
                    memclr_bytes(x)
                    i += 1
                }
            }
        })
    }
    for m in [1, 4, 8, 16, 64] {
        let x = ([byte])::with_length(m << 20)
        b.run(fmt::sprint(m, "M"), function(mutable b: &testing::B) {
            b.set_bytes((m << 20) as int64)
            {
                let mutable i = 0
                while i < b.n {
                    memclr_bytes(x)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_memclr_unaligned runtime.BenchmarkMemclrUnaligned
export function benchmark_memclr_unaligned(mutable b: &testing::B) {
    for off in [0, 1, 4, 7] {
        for n in [5, 16, 64, 256, 4096, 65536] {
            let x = ([byte])::with_length(n + off)
            b.run(fmt::sprint(off, n), function(mutable b: &testing::B) {
                b.set_bytes(n as int64)
                {
                    let mutable i = 0
                    while i < b.n {
                        memclr_bytes(x[off..])
                        i += 1
                    }
                }
            })
        }
    }
    for off in [0, 1, 4, 7] {
        for m in [1, 4, 8, 16, 64] {
            let x = ([byte])::with_length((m << 20) + off)
            b.run(fmt::sprint(off, m, "M"), function(mutable b: &testing::B) {
                b.set_bytes((m << 20) as int64)
                {
                    let mutable i = 0
                    while i < b.n {
                        memclr_bytes(x[off..])
                        i += 1
                    }
                }
            })
        }
    }
}

//go:linkname benchmark_go_memclr runtime.BenchmarkGoMemclr
export function benchmark_go_memclr(b: &testing::B) {
    benchmark_sizes(b, [5, 16, 64, 256], function(mutable b: &testing::B, n: integer) {
        let x = ([byte])::with_length(n)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                x.clear()
                i += 1
            }
        }
    })
}

//go:linkname benchmark_memclr_range runtime.BenchmarkMemclrRange
export function benchmark_memclr_range(mutable b: &testing::B) {
    struct RunData {
        data: [integer],
    }
    let bench_sizes: [RunData] = [RunData { data: [
        1043, 1078, 1894, 1582, 1044, 1165, 1467, 1100, 1919, 1562, 1932, 1645, 1412, 1038, 1576,
        1200, 1029, 1336, 1095, 1494, 1350, 1025, 1502, 1548, 1316, 1296, 1868, 1639, 1546, 1626,
        1642, 1308, 1726, 1665, 1678, 1187, 1515, 1598, 1353, 1237, 1977, 1452, 2012, 1914, 1514,
        1136, 1975, 1618, 1536, 1695, 1600, 1733, 1392, 1099, 1358, 1996, 1224, 1783, 1197, 1838,
        1460, 1556, 1554, 2020
    ] }, RunData { data: [
        3964, 5139, 6573, 7775, 6553, 2413, 3466, 5394, 2469, 7336, 7091, 6745, 4028, 5643, 6164,
        3475, 4138, 6908, 7559, 3335, 5660, 4122, 3945, 2082, 7564, 6584, 5111, 2288, 6789, 2797,
        4928, 7986, 5163, 5447, 2999, 4968, 3174, 3202, 7908, 8137, 4735, 6161, 4646, 7592, 3083,
        5329, 3687, 2754, 3599, 7231, 6455, 2549, 8063, 2189, 7121, 5048, 4277, 6626, 6306, 2815,
        7473, 3963, 7549, 7255
    ] }, RunData { data: [
        16304, 15936, 15760, 4736, 9136, 11184, 10160, 5952, 14560, 15744, 6624, 5872, 13088,
        14656, 14192, 10304, 4112, 10384, 9344, 4496, 11392, 7024, 5200, 10064, 14784, 5808, 13504,
        10480, 8512, 4896, 13264, 5600
    ] }, RunData { data: [164576, 233136, 220224, 183280, 214112, 217248, 228560, 201728] }]
    for t in bench_sizes {
        let mutable total = 0
        let mutable min_len = 0
        let mutable max_len = 0
        for clr_len in t.data {
            max_len = max(max_len, clr_len)
            if clr_len < min_len or min_len == 0 {
                min_len = clr_len
            }
            total += clr_len
        }
        let buffer = ([byte])::with_length(max_len)
        let mutable text = ""
        if min_len >= 1 << 20 {
            text = fmt::sprint(min_len >> 20, "M ", (max_len + (1 << 20) - 1) >> 20, "M")
        } else if min_len >= 1 << 10 {
            text = fmt::sprint(min_len >> 10, "K ", (max_len + (1 << 10) - 1) >> 10, "K")
        } else {
            text = fmt::sprint(min_len, " ", max_len)
        }
        b.run(text, function(mutable b: &testing::B) {
            b.set_bytes(total as int64)
            {
                let mutable i = 0
                while i < b.n {
                    for clr_len in t.data {
                        memclr_bytes(buffer[..<clr_len])
                    }
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_clear_fat3 runtime.BenchmarkClearFat3
export function benchmark_clear_fat3(mutable b: &testing::B) {
    let mutable p = &([byte; 3])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 3])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat4 runtime.BenchmarkClearFat4
export function benchmark_clear_fat4(mutable b: &testing::B) {
    let mutable p = &([uint32; 4 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 4 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat5 runtime.BenchmarkClearFat5
export function benchmark_clear_fat5(mutable b: &testing::B) {
    let mutable p = &([byte; 5])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 5])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat6 runtime.BenchmarkClearFat6
export function benchmark_clear_fat6(mutable b: &testing::B) {
    let mutable p = &([byte; 6])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 6])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat7 runtime.BenchmarkClearFat7
export function benchmark_clear_fat7(mutable b: &testing::B) {
    let mutable p = &([byte; 7])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 7])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat8 runtime.BenchmarkClearFat8
export function benchmark_clear_fat8(mutable b: &testing::B) {
    let mutable p = &([uint32; 8 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 8 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat9 runtime.BenchmarkClearFat9
export function benchmark_clear_fat9(mutable b: &testing::B) {
    let mutable p = &([byte; 9])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 9])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat10 runtime.BenchmarkClearFat10
export function benchmark_clear_fat10(mutable b: &testing::B) {
    let mutable p = &([byte; 10])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 10])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat11 runtime.BenchmarkClearFat11
export function benchmark_clear_fat11(mutable b: &testing::B) {
    let mutable p = &([byte; 11])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 11])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat12 runtime.BenchmarkClearFat12
export function benchmark_clear_fat12(mutable b: &testing::B) {
    let mutable p = &([uint32; 12 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 12 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat13 runtime.BenchmarkClearFat13
export function benchmark_clear_fat13(mutable b: &testing::B) {
    let mutable p = &([byte; 13])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 13])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat14 runtime.BenchmarkClearFat14
export function benchmark_clear_fat14(mutable b: &testing::B) {
    let mutable p = &([byte; 14])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 14])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat15 runtime.BenchmarkClearFat15
export function benchmark_clear_fat15(mutable b: &testing::B) {
    let mutable p = &([byte; 15])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 15])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat16 runtime.BenchmarkClearFat16
export function benchmark_clear_fat16(mutable b: &testing::B) {
    let mutable p = &([uint32; 16 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 16 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat18 runtime.BenchmarkClearFat18
export function benchmark_clear_fat18(mutable b: &testing::B) {
    let mutable p = &([byte; 18])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([byte; 18])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat20 runtime.BenchmarkClearFat20
export function benchmark_clear_fat20(mutable b: &testing::B) {
    let mutable p = &([uint32; 20 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 20 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat24 runtime.BenchmarkClearFat24
export function benchmark_clear_fat24(mutable b: &testing::B) {
    let mutable p = &([uint32; 24 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 24 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat32 runtime.BenchmarkClearFat32
export function benchmark_clear_fat32(mutable b: &testing::B) {
    let mutable p = &([uint32; 32 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 32 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat40 runtime.BenchmarkClearFat40
export function benchmark_clear_fat40(mutable b: &testing::B) {
    let mutable p = &([uint32; 40 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 40 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat48 runtime.BenchmarkClearFat48
export function benchmark_clear_fat48(mutable b: &testing::B) {
    let mutable p = &([uint32; 48 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 48 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat56 runtime.BenchmarkClearFat56
export function benchmark_clear_fat56(mutable b: &testing::B) {
    let mutable p = &([uint32; 56 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 56 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat64 runtime.BenchmarkClearFat64
export function benchmark_clear_fat64(mutable b: &testing::B) {
    let mutable p = &([uint32; 64 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 64 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat72 runtime.BenchmarkClearFat72
export function benchmark_clear_fat72(mutable b: &testing::B) {
    let mutable p = &([uint32; 72 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 72 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat128 runtime.BenchmarkClearFat128
export function benchmark_clear_fat128(mutable b: &testing::B) {
    let mutable p = &([uint32; 128 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 128 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat256 runtime.BenchmarkClearFat256
export function benchmark_clear_fat256(mutable b: &testing::B) {
    let mutable p = &([uint32; 256 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 256 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat512 runtime.BenchmarkClearFat512
export function benchmark_clear_fat512(mutable b: &testing::B) {
    let mutable p = &([uint32; 512 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 512 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat1024 runtime.BenchmarkClearFat1024
export function benchmark_clear_fat1024(mutable b: &testing::B) {
    let mutable p = &([uint32; 1024 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 1024 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat1032 runtime.BenchmarkClearFat1032
export function benchmark_clear_fat1032(mutable b: &testing::B) {
    let mutable p = &([uint32; 1032 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 1032 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_clear_fat1040 runtime.BenchmarkClearFat1040
export function benchmark_clear_fat1040(mutable b: &testing::B) {
    let mutable p = &([uint32; 1040 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = ([uint32; 1040 / 4])::zero()
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat3 runtime.BenchmarkCopyFat3
export function benchmark_copy_fat3(mutable b: &testing::B) {
    let x: [byte; 3] = ([byte; 3])::zero()
    let mutable p = &([byte; 3])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat4 runtime.BenchmarkCopyFat4
export function benchmark_copy_fat4(mutable b: &testing::B) {
    let x: [uint32; 4 / 4] = ([uint32; 1])::zero()
    let mutable p = &([uint32; 4 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat5 runtime.BenchmarkCopyFat5
export function benchmark_copy_fat5(mutable b: &testing::B) {
    let x: [byte; 5] = ([byte; 5])::zero()
    let mutable p = &([byte; 5])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat6 runtime.BenchmarkCopyFat6
export function benchmark_copy_fat6(mutable b: &testing::B) {
    let x: [byte; 6] = ([byte; 6])::zero()
    let mutable p = &([byte; 6])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat7 runtime.BenchmarkCopyFat7
export function benchmark_copy_fat7(mutable b: &testing::B) {
    let x: [byte; 7] = ([byte; 7])::zero()
    let mutable p = &([byte; 7])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat8 runtime.BenchmarkCopyFat8
export function benchmark_copy_fat8(mutable b: &testing::B) {
    let x: [uint32; 8 / 4] = ([uint32; 2])::zero()
    let mutable p = &([uint32; 8 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat9 runtime.BenchmarkCopyFat9
export function benchmark_copy_fat9(mutable b: &testing::B) {
    let x: [byte; 9] = ([byte; 9])::zero()
    let mutable p = &([byte; 9])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat10 runtime.BenchmarkCopyFat10
export function benchmark_copy_fat10(mutable b: &testing::B) {
    let x: [byte; 10] = ([byte; 10])::zero()
    let mutable p = &([byte; 10])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat11 runtime.BenchmarkCopyFat11
export function benchmark_copy_fat11(mutable b: &testing::B) {
    let x: [byte; 11] = ([byte; 11])::zero()
    let mutable p = &([byte; 11])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat12 runtime.BenchmarkCopyFat12
export function benchmark_copy_fat12(mutable b: &testing::B) {
    let x: [uint32; 12 / 4] = ([uint32; 3])::zero()
    let mutable p = &([uint32; 12 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat13 runtime.BenchmarkCopyFat13
export function benchmark_copy_fat13(mutable b: &testing::B) {
    let x: [byte; 13] = ([byte; 13])::zero()
    let mutable p = &([byte; 13])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat14 runtime.BenchmarkCopyFat14
export function benchmark_copy_fat14(mutable b: &testing::B) {
    let x: [byte; 14] = ([byte; 14])::zero()
    let mutable p = &([byte; 14])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat15 runtime.BenchmarkCopyFat15
export function benchmark_copy_fat15(mutable b: &testing::B) {
    let x: [byte; 15] = ([byte; 15])::zero()
    let mutable p = &([byte; 15])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat16 runtime.BenchmarkCopyFat16
export function benchmark_copy_fat16(mutable b: &testing::B) {
    let x: [uint32; 16 / 4] = ([uint32; 4])::zero()
    let mutable p = &([uint32; 16 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat18 runtime.BenchmarkCopyFat18
export function benchmark_copy_fat18(mutable b: &testing::B) {
    let x: [byte; 18] = ([byte; 18])::zero()
    let mutable p = &([byte; 18])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat20 runtime.BenchmarkCopyFat20
export function benchmark_copy_fat20(mutable b: &testing::B) {
    let x: [uint32; 20 / 4] = ([uint32; 5])::zero()
    let mutable p = &([uint32; 20 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat24 runtime.BenchmarkCopyFat24
export function benchmark_copy_fat24(mutable b: &testing::B) {
    let x: [uint32; 24 / 4] = ([uint32; 6])::zero()
    let mutable p = &([uint32; 24 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat32 runtime.BenchmarkCopyFat32
export function benchmark_copy_fat32(mutable b: &testing::B) {
    let x: [uint32; 32 / 4] = ([uint32; 8])::zero()
    let mutable p = &([uint32; 32 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat64 runtime.BenchmarkCopyFat64
export function benchmark_copy_fat64(mutable b: &testing::B) {
    let x: [uint32; 64 / 4] = ([uint32; 16])::zero()
    let mutable p = &([uint32; 64 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat72 runtime.BenchmarkCopyFat72
export function benchmark_copy_fat72(mutable b: &testing::B) {
    let x: [uint32; 72 / 4] = ([uint32; 18])::zero()
    let mutable p = &([uint32; 72 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat128 runtime.BenchmarkCopyFat128
export function benchmark_copy_fat128(mutable b: &testing::B) {
    let x: [uint32; 128 / 4] = ([uint32; 32])::zero()
    let mutable p = &([uint32; 128 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat256 runtime.BenchmarkCopyFat256
export function benchmark_copy_fat256(mutable b: &testing::B) {
    let x: [uint32; 256 / 4] = ([uint32; 64])::zero()
    let mutable p = &([uint32; 256 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat512 runtime.BenchmarkCopyFat512
export function benchmark_copy_fat512(mutable b: &testing::B) {
    let x: [uint32; 512 / 4] = ([uint32; 128])::zero()
    let mutable p = &([uint32; 512 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat520 runtime.BenchmarkCopyFat520
export function benchmark_copy_fat520(mutable b: &testing::B) {
    let x: [uint32; 520 / 4] = ([uint32; 130])::zero()
    let mutable p = &([uint32; 520 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat1024 runtime.BenchmarkCopyFat1024
export function benchmark_copy_fat1024(mutable b: &testing::B) {
    let x: [uint32; 1024 / 4] = ([uint32; 256])::zero()
    let mutable p = &([uint32; 1024 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat1032 runtime.BenchmarkCopyFat1032
export function benchmark_copy_fat1032(mutable b: &testing::B) {
    let x: [uint32; 1032 / 4] = ([uint32; 258])::zero()
    let mutable p = &([uint32; 1032 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_copy_fat1040 runtime.BenchmarkCopyFat1040
export function benchmark_copy_fat1040(mutable b: &testing::B) {
    let x: [uint32; 1040 / 4] = ([uint32; 260])::zero()
    let mutable p = &([uint32; 1040 / 4])::zero()
    escape(p)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *p = x
            i += 1
        }
    }
}

//go:linkname benchmark_issue18740 runtime.BenchmarkIssue18740
// benchmark_issue18740 ensures that memmove uses 4 and 8 byte load/store to move 4 and 8 bytes.
// It used to do 2 2-byte load/stores, which leads to a pipeline stall
// when we try to read the result with one 4-byte load.
export function benchmark_issue18740(mutable b: &testing::B) {
    let benchmarks: [struct { name: string, nbyte: integer, f: ([byte]) -> uint64 }] = [struct { name: string, nbyte: integer, f: ([byte]) -> uint64 } { name: "2byte", nbyte: 2, f: function(buf: [byte]) -> uint64 {
        return binary::little_endian.uint16(buf) as uint64
    } }, struct { name: string, nbyte: integer, f: ([byte]) -> uint64 } { name: "4byte", nbyte: 4, f: function(buf: [byte]) -> uint64 {
        return binary::little_endian.uint32(buf) as uint64
    } }, struct { name: string, nbyte: integer, f: ([byte]) -> uint64 } { name: "8byte", nbyte: 8, f: function(buf: [byte]) -> uint64 {
        return binary::little_endian.uint64(buf)
    } }]
    let g: [byte; 4096] = ([byte; 4096])::zero()
    for bm in benchmarks {
        let buf = ([byte])::with_length(bm.nbyte)
        b.run(bm.name, function(b: &testing::B) {
            {
                let mutable j = 0
                while j < b.n {
                    {
                        let mutable i = 0
                        while i < 4096 {
                            buf[..].copy_from(g[i..])
                            sink += bm.f(buf[..])
                            i += bm.nbyte
                        }
                    }
                    j += 1
                }
            }
        })
    }
}

//go:linkname memclr_sink runtime.memclrSink
let mutable memclr_sink: [int8]

//go:linkname benchmark_memclr_known_size1 runtime.BenchmarkMemclrKnownSize1
export function benchmark_memclr_known_size1(mutable b: &testing::B) {
    let mutable x: [int8; 1] = ([int8; 1])::zero()
    b.set_bytes(1)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size2 runtime.BenchmarkMemclrKnownSize2
export function benchmark_memclr_known_size2(mutable b: &testing::B) {
    let mutable x: [int8; 2] = ([int8; 2])::zero()
    b.set_bytes(2)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size4 runtime.BenchmarkMemclrKnownSize4
export function benchmark_memclr_known_size4(mutable b: &testing::B) {
    let mutable x: [int8; 4] = ([int8; 4])::zero()
    b.set_bytes(4)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size8 runtime.BenchmarkMemclrKnownSize8
export function benchmark_memclr_known_size8(mutable b: &testing::B) {
    let mutable x: [int8; 8] = ([int8; 8])::zero()
    b.set_bytes(8)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size16 runtime.BenchmarkMemclrKnownSize16
export function benchmark_memclr_known_size16(mutable b: &testing::B) {
    let mutable x: [int8; 16] = ([int8; 16])::zero()
    b.set_bytes(16)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size32 runtime.BenchmarkMemclrKnownSize32
export function benchmark_memclr_known_size32(mutable b: &testing::B) {
    let mutable x: [int8; 32] = ([int8; 32])::zero()
    b.set_bytes(32)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size64 runtime.BenchmarkMemclrKnownSize64
export function benchmark_memclr_known_size64(mutable b: &testing::B) {
    let mutable x: [int8; 64] = ([int8; 64])::zero()
    b.set_bytes(64)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size112 runtime.BenchmarkMemclrKnownSize112
export function benchmark_memclr_known_size112(mutable b: &testing::B) {
    let mutable x: [int8; 112] = ([int8; 112])::zero()
    b.set_bytes(112)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size128 runtime.BenchmarkMemclrKnownSize128
export function benchmark_memclr_known_size128(mutable b: &testing::B) {
    let mutable x: [int8; 128] = ([int8; 128])::zero()
    b.set_bytes(128)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size192 runtime.BenchmarkMemclrKnownSize192
export function benchmark_memclr_known_size192(mutable b: &testing::B) {
    let mutable x: [int8; 192] = ([int8; 192])::zero()
    b.set_bytes(192)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size248 runtime.BenchmarkMemclrKnownSize248
export function benchmark_memclr_known_size248(mutable b: &testing::B) {
    let mutable x: [int8; 248] = ([int8; 248])::zero()
    b.set_bytes(248)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size256 runtime.BenchmarkMemclrKnownSize256
export function benchmark_memclr_known_size256(mutable b: &testing::B) {
    let mutable x: [int8; 256] = ([int8; 256])::zero()
    b.set_bytes(256)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size512 runtime.BenchmarkMemclrKnownSize512
export function benchmark_memclr_known_size512(mutable b: &testing::B) {
    let mutable x: [int8; 512] = ([int8; 512])::zero()
    b.set_bytes(512)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size1024 runtime.BenchmarkMemclrKnownSize1024
export function benchmark_memclr_known_size1024(mutable b: &testing::B) {
    let mutable x: [int8; 1024] = ([int8; 1024])::zero()
    b.set_bytes(1024)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size4096 runtime.BenchmarkMemclrKnownSize4096
export function benchmark_memclr_known_size4096(mutable b: &testing::B) {
    let mutable x: [int8; 4096] = ([int8; 4096])::zero()
    b.set_bytes(4096)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memclr_known_size512_ki_b runtime.BenchmarkMemclrKnownSize512KiB
export function benchmark_memclr_known_size512_ki_b(mutable b: &testing::B) {
    let mutable x: [int8; 524288] = ([int8; 524288])::zero()
    b.set_bytes(524288)
    {
        let mutable i = 0
        while i < b.n {
            for a in 0..<x.length() {
                x[a] = 0
            }
            i += 1
        }
    }
    memclr_sink = x[..]
}

//go:linkname benchmark_memmove_known_size112 runtime.BenchmarkMemmoveKnownSize112
export function benchmark_memmove_known_size112(mutable b: &testing::B) {
    struct T {
        x: [int8; 112],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}

//go:linkname benchmark_memmove_known_size128 runtime.BenchmarkMemmoveKnownSize128
export function benchmark_memmove_known_size128(mutable b: &testing::B) {
    struct T {
        x: [int8; 128],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}

//go:linkname benchmark_memmove_known_size192 runtime.BenchmarkMemmoveKnownSize192
export function benchmark_memmove_known_size192(mutable b: &testing::B) {
    struct T {
        x: [int8; 192],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}

//go:linkname benchmark_memmove_known_size248 runtime.BenchmarkMemmoveKnownSize248
export function benchmark_memmove_known_size248(mutable b: &testing::B) {
    struct T {
        x: [int8; 248],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}

//go:linkname benchmark_memmove_known_size256 runtime.BenchmarkMemmoveKnownSize256
export function benchmark_memmove_known_size256(mutable b: &testing::B) {
    struct T {
        x: [int8; 256],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}

//go:linkname benchmark_memmove_known_size512 runtime.BenchmarkMemmoveKnownSize512
export function benchmark_memmove_known_size512(mutable b: &testing::B) {
    struct T {
        x: [int8; 512],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}

//go:linkname benchmark_memmove_known_size1024 runtime.BenchmarkMemmoveKnownSize1024
export function benchmark_memmove_known_size1024(mutable b: &testing::B) {
    struct T {
        x: [int8; 1024],
    }
    let mutable p = &T {}
    let q = &T {}
    b.set_bytes(unsafe::sizeof(T {}) as int64)
    {
        let mutable i = 0
        while i < b.n {
            *p = *q
            i += 1
        }
    }
    memclr_sink = p.x[..]
}
