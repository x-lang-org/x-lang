// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/maphash/maphash_test.go
module maphash

import bytes
import fmt
import hash
import internal.asan
import internal.testhash
import math
import reflect
import strings
import testing
import unsafe

export function test_unseeded_hash(mutable t: &testing::T) {
    let mutable m = ({uint64: struct {}})::new()
    {
        let mutable i = 0
        while i < 1000 {
            let mutable h = &Hash {}
            m[h.sum64()] = struct {}
            i += 1
        }
    }
    if m.length() < 900 {
        t.common.errorf("empty hash not sufficiently random: got %d, want 1000", m.length())
    }
}

export function test_seeded_hash(mutable t: &testing::T) {
    let s = make_seed()
    let mutable m = ({uint64: struct {}})::new()
    {
        let mutable i = 0
        while i < 1000 {
            let mutable h = &Hash {}
            h.set_seed(s)
            m[h.sum64()] = struct {}
            i += 1
        }
    }
    if m.length() != 1 {
        t.common.errorf("seeded hash is random: got %d, want 1", m.length())
    }
}

export function test_hash_grouping(mutable t: &testing::T) {
    let b = bytes::repeat("foo" as [byte], 100)
    let mutable hh = ([&Hash])::with_length(7)
    for i in 0..<hh.length() {
        hh[i] = &Hash {}
    }
    for h in hh[1..] {
        h.set_seed(hh[0].seed())
    }
    hh[0].write(b)
    hh[1].write_string(b as string)
    let write_byte = function(mutable h: &Hash, b: byte) {
        let err = h.write_byte(b)
        if err != nil {
            t.common.fatalf("WriteByte: %v", err)
        }
    }
    let write_single_byte = function(mutable h: &Hash, b: byte) {
        let (_, err) = h.write([b])
        if err != nil {
            t.common.fatalf("Write single byte: %v", err)
        }
    }
    let write_string_single_byte = function(mutable h: &Hash, b: byte) {
        let (_, err) = h.write_string([b] as string)
        if err != nil {
            t.common.fatalf("WriteString single byte: %v", err)
        }
    }
    for (i, x) in b {
        write_byte(hh[2], x)
        write_single_byte(hh[3], x)
        if i == 0 {
            write_byte(hh[4], x)
        } else {
            write_single_byte(hh[4], x)
        }
        write_string_single_byte(hh[5], x)
        if i == 0 {
            write_byte(hh[6], x)
        } else {
            write_string_single_byte(hh[6], x)
        }
    }
    let sum = hh[0].sum64()
    for (i, h) in hh {
        if sum != h.sum64() {
            t.common.errorf("hash %d not identical to a single Write", i)
        }
    }
    {
        let sum1 = bytes(hh[0].seed(), b)
        if sum1 != hh[0].sum64() {
            t.common.errorf("hash using Bytes not identical to a single Write")
        }
    }
    {
        let sum1 = string(hh[0].seed(), b as string)
        if sum1 != hh[0].sum64() {
            t.common.errorf("hash using String not identical to a single Write")
        }
    }
}

export function test_hash_bytes_vs_string(mutable t: &testing::T) {
    let s = "foo"
    let b = s as [byte]
    let mutable h1 = &Hash {}
    let mutable h2 = &Hash {}
    h2.set_seed(h1.seed())
    let (n1, err1) = h1.write_string(s)
    if n1 != s.length() or err1 != nil {
        t.common.fatalf("WriteString(s) = %d, %v, want %d, nil", n1, err1, s.length())
    }
    let (n2, err2) = h2.write(b)
    if n2 != b.length() or err2 != nil {
        t.common.fatalf("Write(b) = %d, %v, want %d, nil", n2, err2, b.length())
    }
    if h1.sum64() != h2.sum64() {
        t.common.errorf("hash of string and bytes not identical")
    }
}

export function test_hash_high_bytes(mutable t: &testing::T) {
    // See issue 34925.
    const N = 10
    let mutable m = ({uint64: struct {}})::new()
    {
        let mutable i = 0
        while i < N {
            let mutable h = &Hash {}
            h.write_string("foo")
            m[h.sum64() >> 32] = struct {}
            i += 1
        }
    }
    if m.length() < N / 2 {
        t.common.errorf("from %d seeds, wanted at least %d different hashes; got %d", N, N / 2, m.length())
    }
}

export function test_repeat(mutable t: &testing::T) {
    let mutable h1 = &Hash {}
    h1.write_string("testing")
    let sum1 = h1.sum64()
    h1.reset()
    h1.write_string("testing")
    let sum2 = h1.sum64()
    if sum1 != sum2 {
        t.common.errorf("different sum after resetting: %#x != %#x", sum1, sum2)
    }
    let mutable h2 = &Hash {}
    h2.set_seed(h1.seed())
    h2.write_string("testing")
    let sum3 = h2.sum64()
    if sum1 != sum3 {
        t.common.errorf("different sum on the same seed: %#x != %#x", sum1, sum3)
    }
}

export function test_seed_from_sum64(mutable t: &testing::T) {
    let mutable h1 = &Hash {}
    h1.write_string("foo")
    let x = h1.sum64()
    let mutable h2 = &Hash {}
    h2.set_seed(h1.seed())
    h2.write_string("foo")
    let y = h2.sum64()
    if x != y {
        t.common.errorf("hashes don't match: want %x, got %x", x, y)
    }
}

export function test_seed_from_seed(mutable t: &testing::T) {
    let mutable h1 = &Hash {}
    h1.write_string("foo")
    _ = h1.seed()
    let x = h1.sum64()
    let mutable h2 = &Hash {}
    h2.set_seed(h1.seed())
    h2.write_string("foo")
    let y = h2.sum64()
    if x != y {
        t.common.errorf("hashes don't match: want %x, got %x", x, y)
    }
}

export function test_seed_from_flush(mutable t: &testing::T) {
    let b = ([byte])::with_length(65)
    let mutable h1 = &Hash {}
    h1.write(b)
    let x = h1.sum64()
    let mutable h2 = &Hash {}
    h2.set_seed(h1.seed())
    h2.write(b)
    let y = h2.sum64()
    if x != y {
        t.common.errorf("hashes don't match: want %x, got %x", x, y)
    }
}

export function test_seed_from_reset(mutable t: &testing::T) {
    let mutable h1 = &Hash {}
    h1.write_string("foo")
    h1.reset()
    h1.write_string("foo")
    let x = h1.sum64()
    let mutable h2 = &Hash {}
    h2.set_seed(h1.seed())
    h2.write_string("foo")
    let y = h2.sum64()
    if x != y {
        t.common.errorf("hashes don't match: want %x, got %x", x, y)
    }
}

function negative_zero<T: float32 | float>() -> T {
    let mutable f: T = T::zero()
    f = -f
    return f
}

export function test_comparable(mutable t: &testing::T) {
    test_comparable_inner(t, 2 as int64)
    test_comparable_inner(t, 8 as uint64)
    test_comparable_inner(t, 12 as uintptr)
    test_comparable_inner(t, "s" as any)
    test_comparable_inner(t, "s")
    test_comparable_inner(t, true)
    test_comparable_inner(t, &float::zero())
    test_comparable_inner(t, 9 as float)
    test_comparable_inner(t, (9i + 1) as complex64)
    test_comparable_inner(t, struct {})
    test_comparable_inner(t, struct { i: integer, u: uint, b: boolean, f: float, p: &integer, a: any } {
        i: 9,
        u: 1,
        b: true,
        f: 9.9,
        p: &integer::zero(),
        a: 1,
    })
    struct S {
        s: string,
    }
    let s1 = S { s: heap_str(t) }
    let s2 = S { s: heap_str(t) }
    if unsafe::string_data(s1.s) == unsafe::string_data(s2.s) {
        t.common.fatalf("unexpected two heapStr ptr equal")
    }
    if s1.s != s2.s {
        t.common.fatalf("unexpected two heapStr value not equal")
    }
    test_comparable_inner(t, s1, s2)
    test_comparable_inner(t, s1.s, s2.s)
    let c1 = Channel<struct {}>::new()
    let c2 = Channel<struct {}>::new()
    test_comparable_inner(t, c1, c1)
    test_comparable_inner(t, nil as Channel<struct {}>)
    test_comparable_inner(t, 0 as float32, negative_zero<float32>())
    test_comparable_inner(t, 0 as float, negative_zero<float>())
    test_comparable_no_equal(t, math::nan(), math::nan())
    test_comparable_no_equal(t, ["a", ""], ["", "a"])
    test_comparable_no_equal(t, struct { a: string, b: string } { a: "foo", b: "" }, struct { a: string, b: string } { a: "", b: "foo" })
    test_comparable_no_equal(t, struct { a: any, b: any } { a: 0 as integer, b: struct {} }, struct { a: any, b: any } { a: struct {}, b: 0 as integer })
    test_comparable_no_equal(t, c1, c2)
}

function test_comparable_no_equal<T: Comparable>(mutable t: &testing::T, v1: T, v2: T) {
    let seed = make_seed()
    if comparable(seed, v1) == comparable(seed, v2) {
        t.common.fatalf("Comparable(seed, %v) == Comparable(seed, %v)", v1, v2)
    }
}

let heap_str_value = "aTestString" as [byte]

function heap_str(t: &testing::T) -> string {
    return heap_str_value as string
}

function test_comparable_inner<T: Comparable>(mutable t: &testing::T, v: T, v2: [T]...) {
    t.run(reflect::type_for<T>().string(), function(mutable t: &testing::T) {
        let mutable a: T = v
        let mutable b: T = v
        if v2.length() != 0 {
            b = v2[0]
        }
        let pa: &T = &a
        let seed = make_seed()
        if comparable(seed, a) != comparable(seed, b) {
            t.common.fatalf("Comparable(seed, %v) != Comparable(seed, %v)", a, b)
        }
        let old = comparable(seed, pa)
        stack_grow(8192)
        let new = comparable(seed, pa)
        if old != new {
            t.common.fatal("Comparable(seed, ptr) != Comparable(seed, ptr)")
        }
    })
}

let mutable use: byte = 0

//go:noinline
function stack_grow(dep: integer) {
    if dep == 0 {
        return
    }
    let mutable local: [byte; 1024] = ([byte; 1024])::zero()
    local[rand_uint64() % 1024] = rand_uint64() as byte
    use = local[rand_uint64() % 1024]
    stack_grow(dep - 1)
}

export function test_write_comparable(mutable t: &testing::T) {
    test_write_comparable_inner(t, 2 as int64)
    test_write_comparable_inner(t, 8 as uint64)
    test_write_comparable_inner(t, 12 as uintptr)
    test_write_comparable_inner(t, "s" as any)
    test_write_comparable_inner(t, "s")
    test_comparable_inner(t, true)
    test_write_comparable_inner(t, &float::zero())
    test_write_comparable_inner(t, 9 as float)
    test_write_comparable_inner(t, (9i + 1) as complex64)
    test_write_comparable_inner(t, struct {})
    test_write_comparable_inner(t, struct { i: integer, u: uint, b: boolean, f: float, p: &integer, a: any } {
        i: 9,
        u: 1,
        b: true,
        f: 9.9,
        p: &integer::zero(),
        a: 1,
    })
    struct S {
        s: string,
    }
    let s1 = S { s: heap_str(t) }
    let s2 = S { s: heap_str(t) }
    if unsafe::string_data(s1.s) == unsafe::string_data(s2.s) {
        t.common.fatalf("unexpected two heapStr ptr equal")
    }
    if s1.s != s2.s {
        t.common.fatalf("unexpected two heapStr value not equal")
    }
    test_write_comparable_inner(t, s1, s2)
    test_write_comparable_inner(t, s1.s, s2.s)
    test_write_comparable_inner(t, 0 as float32, negative_zero<float32>())
    test_write_comparable_inner(t, 0 as float, negative_zero<float>())
    test_write_comparable_no_equal(t, math::nan(), math::nan())
    test_write_comparable_no_equal(t, ["a", ""], ["", "a"])
    test_write_comparable_no_equal(t, struct { a: string, b: string } { a: "foo", b: "" }, struct { a: string, b: string } { a: "", b: "foo" })
    test_write_comparable_no_equal(t, struct { a: any, b: any } { a: 0 as integer, b: struct {} }, struct { a: any, b: any } { a: struct {}, b: 0 as integer })
}

function test_write_comparable_no_equal<T: Comparable>(mutable t: &testing::T, v1: T, v2: T) {
    let seed = make_seed()
    let mutable h1 = Hash {}
    let mutable h2 = Hash {}
    (h1.seed_field, h2.seed_field) = (seed, seed)
    write_comparable(&h1, v1)
    write_comparable(&h2, v2)
    if h1.sum64() == h2.sum64() {
        t.common.fatalf("WriteComparable(seed, %v) == WriteComparable(seed, %v)", v1, v2)
    }
}

function test_write_comparable_inner<T: Comparable>(mutable t: &testing::T, v: T, v2: [T]...) {
    t.run(reflect::type_for<T>().string(), function(mutable t: &testing::T) {
        let mutable a: T = v
        let mutable b: T = v
        if v2.length() != 0 {
            b = v2[0]
        }
        let pa: &T = &a
        let mutable h1 = Hash {}
        let mutable h2 = Hash {}
        h1.seed_field = make_seed()
        h2.seed_field = h1.seed_field
        write_comparable(&h1, a)
        write_comparable(&h2, b)
        if h1.sum64() != h2.sum64() {
            t.common.fatalf("WriteComparable(h, %v) != WriteComparable(h, %v)", a, b)
        }
        write_comparable(&h1, pa)
        let old = h1.sum64()
        stack_grow(8192)
        write_comparable(&h2, pa)
        let new = h2.sum64()
        if old != new {
            t.common.fatal("WriteComparable(seed, ptr) != WriteComparable(seed, ptr)")
        }
    })
}

export function test_comparable_should_panic(mutable t: &testing::T) {
    let s = "s" as [byte]
    let a = s as any
    defer function() {
        let e = recover()
        let (err, ok) = try_as<Error>(e)
        if not ok {
            t.common.fatalf("Comaparable(any([]byte)) should panic")
        }
        let want = "hash of unhashable type []uint8"
        {
            let s = err.error()
            if not strings::contains(s, want) {
                t.common.fatalf("want %s, got %s", want, s)
            }
        }
    }()
    comparable(make_seed(), a)
}

export function test_write_comparable_noncommute(mutable t: &testing::T) {
    let seed = make_seed()
    let mutable h1 = Hash {}
    let mutable h2 = Hash {}
    h1.set_seed(seed)
    h2.set_seed(seed)
    h1.write_string("abc")
    write_comparable(&h1, 123)
    write_comparable(&h2, 123)
    h2.write_string("abc")
    if h1.sum64() == h2.sum64() {
        t.common.errorf("WriteComparable and WriteString unexpectedly commute")
    }
}

export function test_comparable_allocations(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("skip allocation test under -asan")
    }
    let seed = make_seed()
    let x = heap_str(t)
    let mutable allocs = testing::allocs_per_run(10, function() {
        let s = "s" + x
        comparable(seed, s)
    })
    if allocs > 0 {
        t.common.errorf("got %v allocs, want 0", allocs)
    }
    struct S {
        a: integer,
        b: string,
    }
    allocs = testing::allocs_per_run(10, function() {
        let s = S { a: 123, b: "s" + x }
        comparable(seed, s)
    })
    if allocs > 0 {
        t.common.errorf("got %v allocs, want 0", allocs)
    }
}

export function test_hash_interface(t: &testing::T) {
    testhash::test_hash(t, function() -> hash::Hash {
        return &Hash {}
    })
}

function benchmark_size(mutable b: &testing::B, size: integer) {
    let mutable h = &Hash {}
    let buf = ([byte])::with_length(size)
    let s = buf as string
    b.run("Write", function(mutable b: &testing::B) {
        b.set_bytes(size as int64)
        {
            let mutable i = 0
            while i < b.n {
                h.reset()
                h.write(buf)
                h.sum64()
                i += 1
            }
        }
    })
    b.run("Bytes", function(mutable b: &testing::B) {
        b.set_bytes(size as int64)
        let seed = h.seed()
        {
            let mutable i = 0
            while i < b.n {
                bytes(seed, buf)
                i += 1
            }
        }
    })
    b.run("String", function(mutable b: &testing::B) {
        b.set_bytes(size as int64)
        let seed = h.seed()
        {
            let mutable i = 0
            while i < b.n {
                string(seed, s)
                i += 1
            }
        }
    })
}

export function benchmark_hash(mutable b: &testing::B) {
    let sizes = [4, 8, 16, 32, 64, 256, 320, 1024, 4096, 16384]
    for size in sizes {
        b.run(fmt::sprint("n=", size), function(b: &testing::B) {
            benchmark_size(b, size)
        })
    }
}

function benchmark_comparable_inner<T: Comparable>(mutable b: &testing::B, v: T) {
    b.run(reflect::type_for<T>().string(), function(b: &testing::B) {
        let seed = make_seed()
        {
            let mutable i = 0
            while i < b.n {
                comparable(seed, v)
                i += 1
            }
        }
    })
}

export function benchmark_comparable(b: &testing::B) {
    struct TestStruct {
        i: integer,
        u: uint,
        b: boolean,
        f: float,
        p: &integer,
        a: any,
    }
    benchmark_comparable_inner(b, 2 as int64)
    benchmark_comparable_inner(b, 8 as uint64)
    benchmark_comparable_inner(b, 12 as uintptr)
    benchmark_comparable_inner(b, "s" as any)
    benchmark_comparable_inner(b, "s")
    benchmark_comparable_inner(b, true)
    benchmark_comparable_inner(b, &float::zero())
    benchmark_comparable_inner(b, 9 as float)
    benchmark_comparable_inner(b, (9i + 1) as complex64)
    benchmark_comparable_inner(b, struct {})
    benchmark_comparable_inner(b, TestStruct { i: 9, u: 1, b: true, f: 9.9, p: &integer::zero(), a: 1 })
}
