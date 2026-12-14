// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/slice_test.go
module runtime_test

import fmt
import internal.asan
import internal.goexperiment
import internal.msan
import internal.race
import internal.testenv
import runtime
import testing
import unsafe as _

export const N = 20

//go:linkname benchmark_make_slice_copy runtime.BenchmarkMakeSliceCopy
export function benchmark_make_slice_copy(mutable b: &testing::B) {
    const LENGTH = 32
    let bytes = ([byte])::with_length(8 * LENGTH)
    let ints = ([integer])::with_length(LENGTH)
    let ptrs = ([&byte])::with_length(LENGTH)
    b.run("mallocmove", function(mutable b: &testing::B) {
        b.run("Byte", function(b: &testing::B) {
            let mutable x: [byte] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([byte])::with_length(bytes.length())
                    x.copy_from(bytes)
                    i += 1
                }
            }
        })
        b.run("Int", function(b: &testing::B) {
            let mutable x: [integer] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([integer])::with_length(ints.length())
                    x.copy_from(ints)
                    i += 1
                }
            }
        })
        b.run("Ptr", function(b: &testing::B) {
            let mutable x: [&byte] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([&byte])::with_length(ptrs.length())
                    x.copy_from(ptrs)
                    i += 1
                }
            }
        })
    })
    b.run("makecopy", function(mutable b: &testing::B) {
        b.run("Byte", function(b: &testing::B) {
            let mutable x: [byte] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([byte])::with_length(8 * LENGTH)
                    x.copy_from(bytes)
                    i += 1
                }
            }
        })
        b.run("Int", function(b: &testing::B) {
            let mutable x: [integer] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([integer])::with_length(LENGTH)
                    x.copy_from(ints)
                    i += 1
                }
            }
        })
        b.run("Ptr", function(b: &testing::B) {
            let mutable x: [&byte] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([&byte])::with_length(LENGTH)
                    x.copy_from(ptrs)
                    i += 1
                }
            }
        })
    })
    b.run("nilappend", function(mutable b: &testing::B) {
        b.run("Byte", function(b: &testing::B) {
            let mutable x: [byte] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = (nil as [byte]).extend(bytes)
                    _ = x
                    i += 1
                }
            }
        })
        b.run("Int", function(b: &testing::B) {
            let mutable x: [integer] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = (nil as [integer]).extend(ints)
                    _ = x
                    i += 1
                }
            }
        })
        b.run("Ptr", function(b: &testing::B) {
            let mutable x: [&byte] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = (nil as [&byte]).extend(ptrs)
                    _ = x
                    i += 1
                }
            }
        })
    })
}

struct Struct24 {
    a: int64,
    b: int64,
    c: int64,
}

struct Struct32 {
    a: int64,
    b: int64,
    c: int64,
    d: int64,
}

struct Struct40 {
    a: int64,
    b: int64,
    c: int64,
    d: int64,
    e: int64,
}

//go:linkname benchmark_make_slice runtime.BenchmarkMakeSlice
export function benchmark_make_slice(mutable b: &testing::B) {
    const LENGTH = 2
    b.run("Byte", function(b: &testing::B) {
        let mutable x: [byte] = nil
        {
            let mutable i = 0
            while i < b.n {
                x = ([byte])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                _ = x
                i += 1
            }
        }
    })
    b.run("Int16", function(b: &testing::B) {
        let mutable x: [int16] = nil
        {
            let mutable i = 0
            while i < b.n {
                x = ([int16])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                _ = x
                i += 1
            }
        }
    })
    b.run("Int", function(b: &testing::B) {
        let mutable x: [integer] = nil
        {
            let mutable i = 0
            while i < b.n {
                x = ([integer])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                _ = x
                i += 1
            }
        }
    })
    b.run("Ptr", function(b: &testing::B) {
        let mutable x: [&byte] = nil
        {
            let mutable i = 0
            while i < b.n {
                x = ([&byte])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                _ = x
                i += 1
            }
        }
    })
    b.run("Struct", function(mutable b: &testing::B) {
        b.run("24", function(b: &testing::B) {
            let mutable x: [Struct24] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([Struct24])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                    _ = x
                    i += 1
                }
            }
        })
        b.run("32", function(b: &testing::B) {
            let mutable x: [Struct32] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([Struct32])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                    _ = x
                    i += 1
                }
            }
        })
        b.run("40", function(b: &testing::B) {
            let mutable x: [Struct40] = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = ([Struct40])::with_length_and_capacity(LENGTH, 2 * LENGTH)
                    _ = x
                    i += 1
                }
            }
        })
    })
}

//go:linkname benchmark_grow_slice runtime.BenchmarkGrowSlice
export function benchmark_grow_slice(mutable b: &testing::B) {
    b.run("Byte", function(b: &testing::B) {
        let x = ([byte])::with_length(9)
        {
            let mutable i = 0
            while i < b.n {
                _ = (nil as [byte]).extend(x)
                i += 1
            }
        }
    })
    b.run("Int16", function(b: &testing::B) {
        let x = ([int16])::with_length(9)
        {
            let mutable i = 0
            while i < b.n {
                _ = (nil as [int16]).extend(x)
                i += 1
            }
        }
    })
    b.run("Int", function(b: &testing::B) {
        let x = ([integer])::with_length(9)
        {
            let mutable i = 0
            while i < b.n {
                _ = (nil as [integer]).extend(x)
                i += 1
            }
        }
    })
    b.run("Ptr", function(b: &testing::B) {
        let x = ([&byte])::with_length(9)
        {
            let mutable i = 0
            while i < b.n {
                _ = (nil as [&byte]).extend(x)
                i += 1
            }
        }
    })
    b.run("Struct", function(mutable b: &testing::B) {
        b.run("24", function(b: &testing::B) {
            let x = ([Struct24])::with_length(9)
            {
                let mutable i = 0
                while i < b.n {
                    _ = (nil as [Struct24]).extend(x)
                    i += 1
                }
            }
        })
        b.run("32", function(b: &testing::B) {
            let x = ([Struct32])::with_length(9)
            {
                let mutable i = 0
                while i < b.n {
                    _ = (nil as [Struct32]).extend(x)
                    i += 1
                }
            }
        })
        b.run("40", function(b: &testing::B) {
            let x = ([Struct40])::with_length(9)
            {
                let mutable i = 0
                while i < b.n {
                    _ = (nil as [Struct40]).extend(x)
                    i += 1
                }
            }
        })
    })
}

//go:linkname sink_int_slice runtime.SinkIntSlice
export let mutable sink_int_slice: [integer]

//go:linkname sink_int_pointer_slice runtime.SinkIntPointerSlice
export let mutable sink_int_pointer_slice: [&integer]

//go:linkname benchmark_extend_slice runtime.BenchmarkExtendSlice
export function benchmark_extend_slice(mutable b: &testing::B) {
    let length = 4
    b.run("IntSlice", function(b: &testing::B) {
        let mutable s = ([integer])::with_capacity(length)
        {
            let mutable i = 0
            while i < b.n {
                s = s[..<0].with_max_capacity(length / 2).extend(([integer])::with_length(length))
                i += 1
            }
        }
        sink_int_slice = s
    })
    b.run("PointerSlice", function(b: &testing::B) {
        let mutable s = ([&integer])::with_capacity(length)
        {
            let mutable i = 0
            while i < b.n {
                s = s[..<0].with_max_capacity(length / 2).extend(([&integer])::with_length(length))
                i += 1
            }
        }
        sink_int_pointer_slice = s
    })
    b.run("NoGrow", function(b: &testing::B) {
        let mutable s = ([integer])::with_capacity(length)
        {
            let mutable i = 0
            while i < b.n {
                s = s[..<0].with_max_capacity(length).extend(([integer])::with_length(length))
                i += 1
            }
        }
        sink_int_slice = s
    })
}

//go:linkname benchmark_append runtime.BenchmarkAppend
export function benchmark_append(mutable b: &testing::B) {
    b.stop_timer()
    let mutable x = ([integer])::with_capacity(N)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            x = x[0..<0]
            {
                let mutable j = 0
                while j < N {
                    x = x.appending(j)
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_append_grow_byte runtime.BenchmarkAppendGrowByte
export function benchmark_append_grow_byte(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable x: [byte] = nil
            {
                let mutable j = 0
                while j < 1 << 20 {
                    x = x.appending(j as byte)
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_append_grow_string runtime.BenchmarkAppendGrowString
export function benchmark_append_grow_string(b: &testing::B) {
    let s: string = ""
    {
        let mutable i = 0
        while i < b.n {
            let mutable x: [string] = nil
            {
                let mutable j = 0
                while j < 1 << 20 {
                    x = x.appending(s)
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_append_slice runtime.BenchmarkAppendSlice
export function benchmark_append_slice(mutable b: &testing::B) {
    for length in [1, 4, 7, 8, 15, 16, 32] {
        b.run(fmt::sprint(length, "Bytes"), function(b: &testing::B) {
            let mutable x = ([byte])::with_capacity(N)
            let y = ([byte])::with_length(length)
            {
                let mutable i = 0
                while i < b.n {
                    x = x[0..<0]
                    x = x.extend(y)
                    i += 1
                }
            }
        })
    }
}

let mutable blackhole: [byte]

//go:linkname benchmark_append_slice_large runtime.BenchmarkAppendSliceLarge
export function benchmark_append_slice_large(mutable b: &testing::B) {
    for length in [1 << 10, 4 << 10, 16 << 10, 64 << 10, 256 << 10, 1024 << 10] {
        let y = ([byte])::with_length(length)
        b.run(fmt::sprint(length, "Bytes"), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    blackhole = nil
                    blackhole = blackhole.extend(y)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_append_str runtime.BenchmarkAppendStr
export function benchmark_append_str(mutable b: &testing::B) {
    for str in ["1", "1234", "12345678", "1234567890123456", "12345678901234567890123456789012"] {
        b.run(fmt::sprint(str.length(), "Bytes"), function(b: &testing::B) {
            let mutable x = ([byte])::with_capacity(N)
            {
                let mutable i = 0
                while i < b.n {
                    x = x[0..<0]
                    x = x.extend(str)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_append_special_case runtime.BenchmarkAppendSpecialCase
export function benchmark_append_special_case(mutable b: &testing::B) {
    b.stop_timer()
    let mutable x = ([integer])::with_capacity(N)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            x = x[0..<0]
            {
                let mutable j = 0
                while j < N {
                    if x.length() < x.capacity() {
                        x = x[..<x.length() + 1]
                        x[x.length() - 1] = j
                    } else {
                        x = x.appending(j)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

let mutable x: [integer]

function f() -> integer {
    x[..<1][0] = 3
    return 2
}

//go:linkname test_side_effect_order runtime.TestSideEffectOrder
export function test_side_effect_order(mutable t: &testing::T) {
    x = ([integer])::with_capacity(10)
    x = x.appending_all([1, f()])
    if x[0] != 1 or x[1] != 2 {
        t.error("append failed: ", x[0], x[1])
    }
}

//go:linkname test_append_overlap runtime.TestAppendOverlap
export function test_append_overlap(mutable t: &testing::T) {
    let mutable x = "1234" as [byte]
    x = x[1..].extend(x)
    let got = x as string
    let want = "2341234"
    if got != want {
        t.errorf("overlap failed: got %q want %q", got, want)
    }
}

//go:linkname benchmark_copy runtime.BenchmarkCopy
export function benchmark_copy(mutable b: &testing::B) {
    for l in [1, 2, 4, 8, 12, 16, 32, 128, 1024] {
        let buf = ([byte])::with_length(4096)
        b.run(fmt::sprint(l, "Byte"), function(mutable b: &testing::B) {
            let s = ([byte])::with_length(l)
            let mutable n: integer = 0
            {
                let mutable i = 0
                while i < b.n {
                    n = buf.copy_from(s)
                    i += 1
                }
            }
            b.set_bytes(n as int64)
        })
        b.run(fmt::sprint(l, "String"), function(mutable b: &testing::B) {
            let s = ([byte])::with_length(l) as string
            let mutable n: integer = 0
            {
                let mutable i = 0
                while i < b.n {
                    n = buf.copy_from(s)
                    i += 1
                }
            }
            b.set_bytes(n as int64)
        })
    }
}

//go:linkname s_byte runtime.sByte
let mutable s_byte: [byte]

//go:linkname s1_ptr runtime.s1Ptr
let mutable s1_ptr: [uintptr]

//go:linkname s2_ptr runtime.s2Ptr
let mutable s2_ptr: [[uintptr; 2]]

//go:linkname s3_ptr runtime.s3Ptr
let mutable s3_ptr: [[uintptr; 3]]

//go:linkname s4_ptr runtime.s4Ptr
let mutable s4_ptr: [[uintptr; 4]]

//go:linkname benchmark_append_in_place runtime.BenchmarkAppendInPlace
// benchmark_append_in_place tests the performance of append
// when the result is being written back to the same slice.
// In order for the in-place optimization to occur,
// the slice must be referred to by address;
// using a global is an easy way to trigger that.
// We test the "grow" and "no grow" paths separately,
// but not the "normal" (occasionally grow) path,
// because it is a blend of the other two.
// We use small numbers and small sizes in an attempt
// to avoid benchmarking memory allocation and copying.
// We use scalars instead of pointers in an attempt
// to avoid benchmarking the write barriers.
// We benchmark four common sizes (byte, pointer, string/interface, slice),
// and one larger size.
export function benchmark_append_in_place(mutable b: &testing::B) {
    b.run("NoGrow", function(mutable b: &testing::B) {
        const C = 128
        b.run("Byte", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s_byte = ([byte])::with_length(C)
                    {
                        let mutable j = 0
                        while j < C {
                            s_byte = s_byte.appending(0x77)
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("1Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s1_ptr = ([uintptr])::with_length(C)
                    {
                        let mutable j = 0
                        while j < C {
                            s1_ptr = s1_ptr.appending(0x77)
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("2Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s2_ptr = ([[uintptr; 2]])::with_length(C)
                    {
                        let mutable j = 0
                        while j < C {
                            s2_ptr = s2_ptr.appending(([uintptr; 2]) { 0x77, 0x88 })
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("3Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s3_ptr = ([[uintptr; 3]])::with_length(C)
                    {
                        let mutable j = 0
                        while j < C {
                            s3_ptr = s3_ptr.appending(([uintptr; 3]) { 0x77, 0x88, 0x99 })
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("4Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s4_ptr = ([[uintptr; 4]])::with_length(C)
                    {
                        let mutable j = 0
                        while j < C {
                            s4_ptr = s4_ptr.appending(([uintptr; 4]) { 0x77, 0x88, 0x99, 0xAA })
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
    })
    b.run("Grow", function(mutable b: &testing::B) {
        const C = 5
        b.run("Byte", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s_byte = ([byte])::with_length(0)
                    {
                        let mutable j = 0
                        while j < C {
                            s_byte = s_byte.appending(0x77)
                            s_byte = s_byte[..<s_byte.capacity()]
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("1Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s1_ptr = ([uintptr])::with_length(0)
                    {
                        let mutable j = 0
                        while j < C {
                            s1_ptr = s1_ptr.appending(0x77)
                            s1_ptr = s1_ptr[..<s1_ptr.capacity()]
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("2Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s2_ptr = ([[uintptr; 2]])::with_length(0)
                    {
                        let mutable j = 0
                        while j < C {
                            s2_ptr = s2_ptr.appending(([uintptr; 2]) { 0x77, 0x88 })
                            s2_ptr = s2_ptr[..<s2_ptr.capacity()]
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("3Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s3_ptr = ([[uintptr; 3]])::with_length(0)
                    {
                        let mutable j = 0
                        while j < C {
                            s3_ptr = s3_ptr.appending(([uintptr; 3]) { 0x77, 0x88, 0x99 })
                            s3_ptr = s3_ptr[..<s3_ptr.capacity()]
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
        b.run("4Ptr", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    s4_ptr = ([[uintptr; 4]])::with_length(0)
                    {
                        let mutable j = 0
                        while j < C {
                            s4_ptr = s4_ptr.appending(([uintptr; 4]) { 0x77, 0x88, 0x99, 0xAA })
                            s4_ptr = s4_ptr[..<s4_ptr.capacity()]
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        })
    })
}

//go:linkname byte_slice runtime.byteSlice
//go:noinline
function byte_slice(n: integer) -> [byte] {
    let mutable r: [byte] = nil
    for i in 0..<n {
        r = r.appending(i as byte)
    }
    return r
}

//go:linkname test_append_byte_in_loop runtime.TestAppendByteInLoop
export function test_append_byte_in_loop(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if race::ENABLED {
        t.skip("skipping in -race mode")
    }
    if asan::ENABLED or msan::ENABLED {
        t.skip("skipping in sanitizer mode")
    }
    for test in [
        ([integer; 3]) { 0, 0, 0 }, ([integer; 3]) { 1, 1, 8 }, ([integer; 3]) { 2, 1, 8 },
        ([integer; 3]) { 8, 1, 8 }, ([integer; 3]) { 9, 1, 16 }, ([integer; 3]) { 16, 1, 16 },
        ([integer; 3]) { 17, 1, 24 }, ([integer; 3]) { 24, 1, 24 }, ([integer; 3]) { 25, 1, 32 },
        ([integer; 3]) { 32, 1, 32 }, ([integer; 3]) { 33, 1, 64 }, ([integer; 3]) { 48, 1, 64 },
        ([integer; 3]) { 49, 1, 64 }, ([integer; 3]) { 64, 1, 64 }, ([integer; 3]) { 65, 2, 128 }
    ] {
        let n = test[0]
        let mutable want = test[1]
        let want_cap = test[2]
        if goexperiment::RUNTIME_FREEGC and n > 64 {
            want = 1
        }
        let mutable r: [byte] = nil
        let got = testing::allocs_per_run(10, function() {
            r = byte_slice(n)
        })
        if got != want as float {
            t.errorf("for size %d, got %f allocs want %d", n, got, want)
        }
        if r.capacity() != want_cap {
            t.errorf("for size %d, got capacity %d want %d", n, r.capacity(), want_cap)
        }
    }
}

//go:linkname ptr_slice runtime.ptrSlice
//go:noinline
function ptr_slice(n: integer, mutable p: &[&byte]) {
    let mutable r: [&byte] = nil
    for _ in 0..<n {
        r = r.appending(nil)
    }
    *p = r
}

//go:linkname test_append_ptr_in_loop runtime.TestAppendPtrInLoop
export function test_append_ptr_in_loop(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if race::ENABLED {
        t.skip("skipping in -race mode")
    }
    if asan::ENABLED or msan::ENABLED {
        t.skip("skipping in sanitizer mode")
    }
    let mutable tests: [[integer; 3]] = nil
    if runtime::ptr_size == 8 {
        tests = [
            ([integer; 3]) { 0, 0, 0 }, ([integer; 3]) { 1, 1, 1 }, ([integer; 3]) { 2, 1, 2 },
            ([integer; 3]) { 3, 1, 3 }, ([integer; 3]) { 4, 1, 4 }, ([integer; 3]) { 5, 1, 8 },
            ([integer; 3]) { 6, 1, 8 }, ([integer; 3]) { 7, 1, 8 }, ([integer; 3]) { 8, 1, 8 },
            ([integer; 3]) { 9, 2, 16 }
        ]
    } else {
        tests = [
            ([integer; 3]) { 0, 0, 0 }, ([integer; 3]) { 1, 1, 2 }, ([integer; 3]) { 2, 1, 2 },
            ([integer; 3]) { 3, 1, 4 }, ([integer; 3]) { 4, 1, 4 }, ([integer; 3]) { 5, 1, 6 },
            ([integer; 3]) { 6, 1, 6 }, ([integer; 3]) { 7, 1, 8 }, ([integer; 3]) { 8, 1, 8 },
            ([integer; 3]) { 9, 1, 16 }, ([integer; 3]) { 10, 1, 16 }, ([integer; 3]) { 11, 1, 16 },
            ([integer; 3]) { 12, 1, 16 }, ([integer; 3]) { 13, 1, 16 }, ([integer; 3]) { 14, 1, 16 },
            ([integer; 3]) { 15, 1, 16 }, ([integer; 3]) { 16, 1, 16 }, ([integer; 3]) { 17, 2, 32 }
        ]
    }
    for test in tests {
        let n = test[0]
        let want = test[1]
        let want_cap = test[2]
        let mutable r: [&byte] = nil
        let got = testing::allocs_per_run(10, function() {
            ptr_slice(n, &r)
        })
        if got != want as float {
            t.errorf("for size %d, got %f allocs want %d", n, got, want)
        }
        if r.capacity() != want_cap {
            t.errorf("for size %d, got capacity %d want %d", n, r.capacity(), want_cap)
        }
    }
}

//go:linkname byte_cap_slice runtime.byteCapSlice
//go:noinline
function byte_cap_slice(n: integer) -> ([byte], integer) {
    let mutable r: [byte] = nil
    for i in 0..<n {
        r = r.appending(i as byte)
    }
    return (r, r.capacity())
}

//go:linkname test_append_byte_cap_in_loop runtime.TestAppendByteCapInLoop
export function test_append_byte_cap_in_loop(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if race::ENABLED {
        t.skip("skipping in -race mode")
    }
    if asan::ENABLED or msan::ENABLED {
        t.skip("skipping in sanitizer mode")
    }
    for test in [
        ([integer; 3]) { 0, 0, 0 }, ([integer; 3]) { 1, 1, 8 }, ([integer; 3]) { 2, 1, 8 },
        ([integer; 3]) { 8, 1, 8 }, ([integer; 3]) { 9, 1, 16 }, ([integer; 3]) { 16, 1, 16 },
        ([integer; 3]) { 17, 1, 24 }, ([integer; 3]) { 24, 1, 24 }, ([integer; 3]) { 25, 1, 32 },
        ([integer; 3]) { 32, 1, 32 }, ([integer; 3]) { 33, 1, 64 }, ([integer; 3]) { 48, 1, 64 },
        ([integer; 3]) { 49, 1, 64 }, ([integer; 3]) { 64, 1, 64 }, ([integer; 3]) { 65, 2, 128 }
    ] {
        let n = test[0]
        let mutable want = test[1]
        let want_cap = test[2]
        if goexperiment::RUNTIME_FREEGC and n > 64 {
            want = 1
        }
        let mutable r: [byte] = nil
        let got = testing::allocs_per_run(10, function() {
            (r, _) = byte_cap_slice(n)
        })
        if got != want as float {
            t.errorf("for size %d, got %f allocs want %d", n, got, want)
        }
        if r.capacity() != want_cap {
            t.errorf("for size %d, got capacity %d want %d", n, r.capacity(), want_cap)
        }
    }
}

//go:linkname test_append_generic runtime.TestAppendGeneric
export function test_append_generic(mutable t: &testing::T) {
    type I = &integer
    let r = test_append_generic_inner<I>(100)
    if r.length() != 100 {
        t.errorf("bad length")
    }
}

//go:noinline
function test_append_generic_inner<E>(n: integer) -> [E] {
    let mutable r: [E] = nil
    let z: E = E::zero()
    for _ in 0..<n {
        r = r.appending(z)
    }
    return r
}

//go:linkname append_some_bytes runtime.appendSomeBytes
function append_some_bytes(mutable r: [byte], s: [byte]) -> [byte] {
    for b in s {
        r = r.appending(b)
    }
    return r
}

//go:linkname test_append_of_arg runtime.TestAppendOfArg
export function test_append_of_arg(mutable t: &testing::T) {
    let mutable r = ([byte])::with_length(24)
    {
        let mutable i = 0
        while i < 24 {
            r[i] = i as byte
            i += 1
        }
    }
    append_some_bytes(r, [25, 26, 27])
    let mutable s = ([byte])::with_length(24)
    {
        let mutable i = 0
        while i < 24 {
            s[i] = 99
            i += 1
        }
    }
    append_some_bytes(s, [99, 99, 99])
    for (i, b) in r {
        if b != i as byte {
            t.errorf("r[%d]=%d, want %d", i, b, i as byte)
        }
    }
}

//go:linkname benchmark_append_in_loop runtime.BenchmarkAppendInLoop
export function benchmark_append_in_loop(mutable b: &testing::B) {
    for size in [0, 1, 8, 16, 32, 64, 128] {
        b.run(fmt::sprintf("%d", size), function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                byte_slice(size)
            }
        })
    }
}

//go:linkname test_move_to_heap_early runtime.TestMoveToHeapEarly
export function test_move_to_heap_early(t: &testing::T) {
    let mutable x: [integer] = nil
    let y = x
    for _ in 0..<5 {
        x = x.appending(5)
    }
    _ = y
}

//go:linkname test_move_to_heap_cap runtime.TestMoveToHeapCap
export function test_move_to_heap_cap(mutable t: &testing::T) {
    let mutable c: integer = 0
    let r = function() -> [byte] {
        let mutable s: [byte] = nil
        for i in 0..<10 {
            s = s.appending(i as byte)
        }
        c = s.capacity()
        return s
    }()
    if c != r.capacity() {
        t.errorf("got cap=%d, want %d", c, r.capacity())
    }
    sink_slice = r
}

//go:noinline
function runit(f: () -> unit) {
    f()
}

//go:linkname test_move_to_heap_closure1 runtime.TestMoveToHeapClosure1
export function test_move_to_heap_closure1(mutable t: &testing::T) {
    let mutable c: integer = 0
    let r = function() -> [byte] {
        let mutable s: [byte] = nil
        for i in 0..<10 {
            s = s.appending(i as byte)
        }
        runit(function() {
            c = s.capacity()
        })
        return s
    }()
    if c != r.capacity() {
        t.errorf("got cap=%d, want %d", c, r.capacity())
    }
    sink_slice = r
}

//go:linkname test_move_to_heap_closure2 runtime.TestMoveToHeapClosure2
export function test_move_to_heap_closure2(mutable t: &testing::T) {
    let mutable c: integer = 0
    let r = function() -> [byte] {
        let mutable s: [byte] = nil
        for i in 0..<10 {
            s = s.appending(i as byte)
        }
        c = function() -> integer {
            return s.capacity()
        }()
        return s
    }()
    if c != r.capacity() {
        t.errorf("got cap=%d, want %d", c, r.capacity())
    }
    sink_slice = r
}

//go:linkname build_closure runtime.buildClosure
//go:noinline
function build_closure(mutable t: &testing::T) -> ([byte], () -> unit) {
    let mutable s: [byte] = nil
    for i in 0..<20 {
        s = s.appending(i as byte)
    }
    let c = function() {
        for (i, b) in s {
            if b != i as byte {
                t.errorf("s[%d]=%d, want %d", i, b, i)
            }
        }
    }
    return (s, c)
}

//go:linkname test_move_to_heap_closure3 runtime.TestMoveToHeapClosure3
export function test_move_to_heap_closure3(t: &testing::T) {
    let (_, f) = build_closure(t)
    overwrite_stack(0)
    f()
}

//go:linkname overwrite_stack runtime.overwriteStack
//go:noinline
function overwrite_stack(n: integer) -> uint64 {
    let mutable x: [uint64; 100] = ([uint64; 100])::zero()
    for i in 0..<x.length() {
        x[i] = 0xabcdabcdabcdabcd
    }
    return x[n]
}

//go:linkname sink_slice runtime.sinkSlice
let mutable sink_slice: [byte]
