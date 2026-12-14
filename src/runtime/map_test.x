// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/map_test.go
module runtime_test

import fmt
import internal.abi
import internal.goarch
import internal.runtime.maps
import internal.testenv
import math
import os
import reflect
import runtime
import slices
import strconv
import strings
import sync
import testing
import unsafe

//go:linkname test_negative_zero runtime.TestNegativeZero
// negative zero is a good test because:
// 1. 0 and -0 are equal, yet have distinct representations.
// 2. 0 is represented as all zeros, -0 isn't.
// I'm not sure the language spec actually requires this behavior,
// but it's what the current map implementation does.
export function test_negative_zero(mutable t: &testing::T) {
    let mutable m = ({float: boolean})::with_capacity(0)
    m[+0.0] = true
    m[math::copysign(0.0, -1.0)] = true
    if m.length() != 1 {
        t.error("length wrong")
    }
    for k in m.keys() {
        if math::copysign(1.0, k) > 0 {
            t.error("wrong sign")
        }
    }
    m = ({float: boolean})::with_capacity(0)
    m[math::copysign(0.0, -1.0)] = true
    m[+0.0] = true
    if m.length() != 1 {
        t.error("length wrong")
    }
    for k in m.keys() {
        if math::copysign(1.0, k) < 0 {
            t.error("wrong sign")
        }
    }
}

//go:linkname test_map_nan runtime.testMapNan
function test_map_nan(mutable t: &testing::T, m: {float: integer}) {
    if m.length() != 3 {
        t.error("length wrong")
    }
    let mutable s = 0
    for (k, v) in m {
        if k == k {
            t.error("nan disappeared")
        }
        if v & (v - 1) != 0 {
            t.error("value wrong")
        }
        s |= v
    }
    if s != 7 {
        t.error("values wrong")
    }
}

//go:linkname test_map_assignment_nan runtime.TestMapAssignmentNan
// nan is a good test because nan != nan, and nan has
// a randomized hash value.
export function test_map_assignment_nan(t: &testing::T) {
    let mutable m = ({float: integer})::with_capacity(0)
    let nan = math::nan()
    m[nan] = 1
    m[nan] = 2
    m[nan] = 4
    test_map_nan(t, m)
}

//go:linkname test_map_operator_assignment_nan runtime.TestMapOperatorAssignmentNan
// nan is a good test because nan != nan, and nan has
// a randomized hash value.
export function test_map_operator_assignment_nan(t: &testing::T) {
    let mutable m = ({float: integer})::with_capacity(0)
    let nan = math::nan()
    m[nan] += 1
    m[nan] += 2
    m[nan] += 4
    test_map_nan(t, m)
}

//go:linkname test_map_operator_assignment runtime.TestMapOperatorAssignment
export function test_map_operator_assignment(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::with_capacity(0)
    m[0] = 12345
    m[0] += 67890
    m[0] /= 123
    m[0] %= 456
    const WANT = (12345 + 67890) / 123 % 456
    {
        let got = m[0]
        if got != WANT {
            t.errorf("got %d, want %d", got, WANT)
        }
    }
}

//go:linkname sink_append runtime.sinkAppend
let mutable sink_append: boolean

//go:linkname test_map_append_assignment runtime.TestMapAppendAssignment
export function test_map_append_assignment(mutable t: &testing::T) {
    let mutable m = ({integer: [integer]})::with_capacity(0)
    m[0] = nil
    m[0] = m[0].appending(12345)
    m[0] = m[0].appending(67890)
    (sink_append, m[0]) = (not sink_append, m[0].appending_all([123, 456]))
    let a = [7, 8, 9, 0]
    m[0] = m[0].extend(a)
    let want = [12345, 67890, 123, 456, 7, 8, 9, 0]
    {
        let got = m[0]
        if not slices::equal(got, want) {
            t.errorf("got %v, want %v", got, want)
        }
    }
}

//go:linkname test_alias runtime.TestAlias
// Maps aren't actually copied on assignment.
export function test_alias(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::with_capacity(0)
    m[0] = 5
    let mutable n = m
    n[0] = 6
    if m[0] != 6 {
        t.error("alias didn't work")
    }
}

//go:linkname test_grow_with_nan runtime.TestGrowWithNaN
export function test_grow_with_nan(mutable t: &testing::T) {
    let mutable m = ({float: integer})::with_capacity(4)
    let nan = math::nan()
    m[nan] = 1
    m[nan] = 2
    m[nan] += 4
    let mutable cnt = 0
    let mutable s = 0
    let mutable growflag = true
    for (k, v) in m {
        if growflag {
            {
                let mutable i = 0
                while i < 50 {
                    m[i as float] = i
                    i += 1
                }
            }
            {
                let mutable i = 50
                while i < 100 {
                    m[i as float] += i
                    i += 1
                }
            }
            growflag = false
        }
        if k != k {
            cnt += 1
            s |= v
        }
    }
    if cnt != 3 {
        t.error("NaN keys lost during grow")
    }
    if s != 7 {
        t.error("NaN values lost during grow")
    }
}

export struct FloatInt {
    x: float,
    y: integer,
}

//go:linkname test_grow_with_negative_zero runtime.TestGrowWithNegativeZero
export function test_grow_with_negative_zero(mutable t: &testing::T) {
    let negzero = math::copysign(0.0, -1.0)
    let mutable m = ({FloatInt: integer})::with_capacity(4)
    m[FloatInt { x: 0.0, y: 0 }] = 1
    m[FloatInt { x: 0.0, y: 1 }] += 2
    m[FloatInt { x: 0.0, y: 2 }] += 4
    m[FloatInt { x: 0.0, y: 3 }] = 8
    let mutable growflag = true
    let mutable s = 0
    let mutable cnt = 0
    let mutable negcnt = 0
    for (k, v) in m {
        if v == 0 {
            continue
        }
        cnt += 1
        if math::copysign(1.0, k.x) < 0 {
            if v & 16 == 0 {
                t.error("key/value not updated together 1")
            }
            negcnt += 1
            s |= v & 15
        } else {
            if v & 16 == 16 {
                t.error("key/value not updated together 2", k, v)
            }
            s |= v
        }
        if growflag {
            {
                let mutable i = 0
                while i < 100 {
                    m[FloatInt { x: 3.0, y: i }] = 0
                    i += 1
                }
            }
            m[FloatInt { x: negzero, y: 0 }] = 1 | 16
            m[FloatInt { x: negzero, y: 1 }] = 2 | 16
            m[FloatInt { x: negzero, y: 2 }] = 4 | 16
            m[FloatInt { x: negzero, y: 3 }] = 8 | 16
            growflag = false
        }
    }
    if s != 15 {
        t.error("entry missing", s)
    }
    if cnt != 4 {
        t.error("wrong number of entries returned by iterator", cnt)
    }
    if negcnt != 3 {
        t.error("update to negzero missed by iteration", negcnt)
    }
}

//go:linkname test_iter_grow_and_delete runtime.TestIterGrowAndDelete
export function test_iter_grow_and_delete(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::with_capacity(4)
    {
        let mutable i = 0
        while i < 100 {
            m[i] = i
            i += 1
        }
    }
    let mutable growflag = true
    for k in m.keys() {
        if growflag {
            {
                let mutable i = 100
                while i < 1000 {
                    m[i] = i
                    i += 1
                }
            }
            {
                let mutable i = 1
                while i < 1000 {
                    m.remove(i)
                    i += 2
                }
            }
            growflag = false
        } else {
            if k & 1 == 1 {
                t.error("odd value returned")
            }
        }
    }
}

//go:linkname test_iter_grow_with_gc runtime.TestIterGrowWithGC
// make sure old bucket arrays don't get GCd while
// an iterator is still using them.
export function test_iter_grow_with_gc(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::with_capacity(4)
    {
        let mutable i = 0
        while i < 8 {
            m[i] = i
            i += 1
        }
    }
    {
        let mutable i = 8
        while i < 16 {
            m[i] += i
            i += 1
        }
    }
    let mutable growflag = true
    let mutable bitmask = 0
    for k in m.keys() {
        if k < 16 {
            bitmask |= 1 << (k as uint)
        }
        if growflag {
            {
                let mutable i = 100
                while i < 1000 {
                    m[i] = i
                    i += 1
                }
            }
            runtime::gc()
            growflag = false
        }
    }
    if bitmask != (1 << 16) - 1 {
        t.error("missing key", bitmask)
    }
}

//go:linkname test_concurrent_reads_after_growth_inner runtime.testConcurrentReadsAfterGrowth
function test_concurrent_reads_after_growth_inner(mutable t: &testing::T, use_reflect: boolean) {
    t.parallel()
    if runtime::gomaxprocs(-1) == 1 {
        defer runtime::gomaxprocs(runtime::gomaxprocs(16))
    }
    let mutable num_loop = 10
    let mutable num_grow_step = 250
    let num_reader = 16
    if testing::short() {
        (num_loop, num_grow_step) = (2, 100)
    }
    {
        let mutable i = 0
        while i < num_loop {
            let mutable m = ({integer: integer})::with_capacity(0)
            {
                let mutable gs = 0
                while gs < num_grow_step {
                    m[gs] = gs
                    let mutable wg = sync::WaitGroup {}
                    wg.add(num_reader * 2)
                    {
                        let mutable nr = 0
                        while nr < num_reader {
                            concurrently { function() {
                                defer wg.done()
                                for _ in m.keys() {
                                }
                            }() }
                            concurrently { function() {
                                defer wg.done()
                                {
                                    let mutable key = 0
                                    while key < gs {
                                        _ = m[key]
                                        key += 1
                                    }
                                }
                            }() }
                            if use_reflect {
                                wg.add(1)
                                concurrently { function() {
                                    defer wg.done()
                                    let mv = reflect::value_of(m)
                                    let keys = mv.map_keys()
                                    for k in keys {
                                        mv.map_index(k)
                                    }
                                }() }
                            }
                            nr += 1
                        }
                    }
                    wg.wait()
                    gs += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_concurrent_reads_after_growth runtime.TestConcurrentReadsAfterGrowth
export function test_concurrent_reads_after_growth(t: &testing::T) {
    test_concurrent_reads_after_growth_inner(t, false)
}

//go:linkname test_concurrent_reads_after_growth_reflect runtime.TestConcurrentReadsAfterGrowthReflect
export function test_concurrent_reads_after_growth_reflect(t: &testing::T) {
    test_concurrent_reads_after_growth_inner(t, true)
}

//go:linkname test_big_items runtime.TestBigItems
export function test_big_items(mutable t: &testing::T) {
    let mutable key: [string; 256] = ([string; 256])::zero()
    {
        let mutable i = 0
        while i < 256 {
            key[i] = "foo"
            i += 1
        }
    }
    let mutable m = ({[string; 256]: [string; 256]})::with_capacity(4)
    {
        let mutable i = 0
        while i < 100 {
            key[37] = fmt::sprintf("string%02d", i)
            m[key] = key
            i += 1
        }
    }
    let mutable keys: [string; 100] = ([string; 100])::zero()
    let mutable values: [string; 100] = ([string; 100])::zero()
    let mutable i = 0
    for (k, v) in m {
        keys[i] = k[37]
        values[i] = v[37]
        i += 1
    }
    slices::sort(keys[..])
    slices::sort(values[..])
    {
        let mutable i = 0
        while i < 100 {
            if keys[i] != fmt::sprintf("string%02d", i) {
                t.errorf("#%d: missing key: %v", i, keys[i])
            }
            if values[i] != fmt::sprintf("string%02d", i) {
                t.errorf("#%d: missing value: %v", i, values[i])
            }
            i += 1
        }
    }
}

//go:linkname test_map_huge_zero runtime.TestMapHugeZero
export function test_map_huge_zero(mutable t: &testing::T) {
    type T = [byte; 4000]
    let m = ({integer: T})::new()
    let x = m[0]
    if x != T::zero() {
        t.errorf("map value not zero")
    }
    let (y, ok) = m[0]
    if ok {
        t.errorf("map value should be missing")
    }
    if y != T::zero() {
        t.errorf("map value not zero")
    }
}

struct Empty {}

//go:linkname test_empty_key_and_value runtime.TestEmptyKeyAndValue
export function test_empty_key_and_value(mutable t: &testing::T) {
    let mutable a = ({integer: Empty})::with_capacity(4)
    let mutable b = ({Empty: integer})::with_capacity(4)
    let mutable c = ({Empty: Empty})::with_capacity(4)
    a[0] = Empty {}
    b[Empty {}] = 0
    b[Empty {}] = 1
    c[Empty {}] = Empty {}
    if a.length() != 1 {
        t.errorf("empty value insert problem")
    }
    if b.length() != 1 {
        t.errorf("empty key insert problem")
    }
    if c.length() != 1 {
        t.errorf("empty key+value insert problem")
    }
    if b[Empty {}] != 1 {
        t.errorf("empty key returned wrong value")
    }
}

//go:linkname test_single_bucket_map_string_keys_dup_len runtime.TestSingleBucketMapStringKeys_DupLen
// Tests a map with a single bucket, with same-lengthed short keys
// ("quick keys") as well as long keys.
export function test_single_bucket_map_string_keys_dup_len(t: &testing::T) {
    test_map_lookups(t, {
        "x": "x1val",
        "xx": "x2val",
        "foo": "fooval",
        "bar": "barval",
        "xxxx": "x4val",
        strings::repeat("x", 128): "longval1",
        strings::repeat("y", 128): "longval2",
    })
}

//go:linkname test_single_bucket_map_string_keys_no_dup_len runtime.TestSingleBucketMapStringKeys_NoDupLen
// Tests a map with a single bucket, with all keys having different lengths.
export function test_single_bucket_map_string_keys_no_dup_len(t: &testing::T) {
    test_map_lookups(t, {
        "x": "x1val",
        "xx": "x2val",
        "foo": "fooval",
        "xxxx": "x4val",
        "xxxxx": "x5val",
        "xxxxxx": "x6val",
        strings::repeat("x", 128): "longval",
    })
}

//go:linkname test_map_lookups runtime.testMapLookups
function test_map_lookups(mutable t: &testing::T, m: {string: string}) {
    for (k, v) in m {
        if m[k] != v {
            t.fatalf("m[%q] = %q; want %q", k, m[k], v)
        }
    }
}

//go:linkname test_map_nan_grow_iterator runtime.TestMapNanGrowIterator
// Tests whether the iterator returns the right elements when
// started in the middle of a grow, when the keys are NaNs.
export function test_map_nan_grow_iterator(mutable t: &testing::T) {
    let mutable m = ({float: integer})::new()
    let nan = math::nan()
    const N_BUCKETS = 16
    let n_keys = (N_BUCKETS * runtime::hash_load) as integer
    {
        let mutable i = 0
        while i < n_keys {
            m[nan] = i
            i += 1
        }
    }
    m[1.0] = 1
    m.remove(1.0)
    let mutable found = ({integer: struct {}})::new()
    for v in m.values() {
        if v != -1 {
            {
                let (_, repeat) = found[v]
                if repeat {
                    t.fatalf("repeat of value %d", v)
                }
            }
            found[v] = struct {}
        }
        if found.length() == n_keys / 2 {
            {
                let mutable i = 0
                while i < N_BUCKETS {
                    m.remove(1.0)
                    i += 1
                }
            }
        }
    }
    if found.length() != n_keys {
        t.fatalf("missing value")
    }
}

//go:linkname test_map_sparse_iter_order runtime.TestMapSparseIterOrder
// Issue 8410
export function test_map_sparse_iter_order(mutable t: &testing::T) {
    label 'next_round:
    let mutable round = 0
    while round < 10 {
        let mutable m = ({integer: boolean})::new()
        {
            let mutable i = 0
            while i < 1000 {
                m[i] = true
                i += 1
            }
        }
        {
            let mutable i = 20
            while i < 1000 {
                m.remove(i)
                i += 1
            }
        }
        let mutable first: [integer] = nil
        for i in m.keys() {
            first = first.appending(i)
        }
        {
            let mutable n = 0
            while n < 800 {
                let mutable idx = 0
                for i in m.keys() {
                    if i != first[idx] {
                        round += 1
                        continue 'next_round
                    }
                    idx += 1
                }
                n += 1
            }
        }
        t.fatalf("constant iteration order on round %d: %v", round, first)
        round += 1
    }
}

//go:linkname test_map_iter_duplicate runtime.TestMapIterDuplicate
// Map iteration must not return duplicate entries.
export function test_map_iter_duplicate(mutable t: &testing::T) {
    for _ in 0..<1000 {
        let mutable m = ({integer: boolean})::new()
        {
            let mutable i = 0
            while i < 1000 {
                m[i] = true
                i += 1
            }
        }
        {
            let mutable i = 20
            while i < 1000 {
                m.remove(i)
                i += 1
            }
        }
        let mutable want: [integer] = nil
        {
            let mutable i = 0
            while i < 20 {
                want = want.appending(i)
                i += 1
            }
        }
        let mutable got: [integer] = nil
        for i in m.keys() {
            got = got.appending(i)
        }
        slices::sort(got)
        if not reflect::deep_equal(got, want) {
            t.errorf("iteration got %v want %v\n", got, want)
        }
    }
}

//go:linkname test_map_string_bytes_lookup runtime.TestMapStringBytesLookup
export function test_map_string_bytes_lookup(mutable t: &testing::T) {
    let m = { "1000000000000000000000000000000000000000000000000": 1, "2000000000000000000000000000000000000000000000000": 2 }
    let mutable buf = "1000000000000000000000000000000000000000000000000" as [byte]
    {
        let x = m[buf as string]
        if x != 1 {
            t.errorf("m[string([]byte(\"1\"))] = %d, want 1", x)
        }
    }
    buf[0] = '2'
    {
        let x = m[buf as string]
        if x != 2 {
            t.errorf("m[string([]byte(\"2\"))] = %d, want 2", x)
        }
    }
    let mutable x: integer = 0
    let mutable n = testing::allocs_per_run(100, function() {
        x += m[buf as string]
    })
    if n != 0 {
        t.errorf("AllocsPerRun for m[string(buf)] = %v, want 0", n)
    }
    x = 0
    n = testing::allocs_per_run(100, function() {
        let (y, ok) = m[buf as string]
        if not ok {
            panic("!ok")
        }
        x += y
    })
    if n != 0 {
        t.errorf("AllocsPerRun for x,ok = m[string(buf)] = %v, want 0", n)
    }
}

//go:linkname test_map_large_key_no_pointer runtime.TestMapLargeKeyNoPointer
export function test_map_large_key_no_pointer(mutable t: &testing::T) {
    const I = 1000
    const N = 64
    type T = [integer; N]
    let mutable m = ({T: integer})::new()
    {
        let mutable i = 0
        while i < I {
            let mutable v: T = T::zero()
            {
                let mutable j = 0
                while j < N {
                    v[j] = i + j
                    j += 1
                }
            }
            m[v] = i
            i += 1
        }
    }
    runtime::gc()
    {
        let mutable i = 0
        while i < I {
            let mutable v: T = T::zero()
            {
                let mutable j = 0
                while j < N {
                    v[j] = i + j
                    j += 1
                }
            }
            if m[v] != i {
                t.fatalf("corrupted map: want %+v, got %+v", i, m[v])
            }
            i += 1
        }
    }
}

//go:linkname test_map_large_val_no_pointer runtime.TestMapLargeValNoPointer
export function test_map_large_val_no_pointer(mutable t: &testing::T) {
    const I = 1000
    const N = 64
    type T = [integer; N]
    let mutable m = ({integer: T})::new()
    {
        let mutable i = 0
        while i < I {
            let mutable v: T = T::zero()
            {
                let mutable j = 0
                while j < N {
                    v[j] = i + j
                    j += 1
                }
            }
            m[i] = v
            i += 1
        }
    }
    runtime::gc()
    {
        let mutable i = 0
        while i < I {
            let mutable v: T = T::zero()
            {
                let mutable j = 0
                while j < N {
                    v[j] = i + j
                    j += 1
                }
            }
            let v1 = m[i]
            {
                let mutable j = 0
                while j < N {
                    if v1[j] != v[j] {
                        t.fatalf("corrupted map: want %+v, got %+v", v, v1)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_ignore_bogus_map_hint runtime.TestIgnoreBogusMapHint
// Test that making a map with a large or invalid hint
// doesn't panic. (Issue 19926).
export function test_ignore_bogus_map_hint(t: &testing::T) {
    for hint in [-1, 1 << 62] {
        _ = ({integer: integer})::with_capacity(hint)
    }
}

//go:linkname test_non_escaping_map_variable runtime.testNonEscapingMapVariable
let test_non_escaping_map_variable: integer = 8

//go:linkname test_non_escaping_map runtime.TestNonEscapingMap
export function test_non_escaping_map(mutable t: &testing::T) {
    let mutable n = testing::allocs_per_run(1000, function() {
        let mutable m = ({integer: integer})::new()
        m[0] = 0
    })
    if n != 0 {
        t.errorf("mapliteral: want 0 allocs, got %v", n)
    }
    n = testing::allocs_per_run(1000, function() {
        let mutable m = ({integer: integer})::new()
        m[0] = 0
    })
    if n != 0 {
        t.errorf("no hint: want 0 allocs, got %v", n)
    }
    n = testing::allocs_per_run(1000, function() {
        let mutable m = ({integer: integer})::with_capacity(8)
        m[0] = 0
    })
    if n != 0 {
        t.errorf("with small hint: want 0 allocs, got %v", n)
    }
    n = testing::allocs_per_run(1000, function() {
        let mutable m = ({integer: integer})::with_capacity(test_non_escaping_map_variable)
        m[0] = 0
    })
    if n != 0 {
        t.errorf("with variable hint: want 0 allocs, got %v", n)
    }
}

//go:linkname test_defer_delete_slow runtime.TestDeferDeleteSlow
export function test_defer_delete_slow(mutable t: &testing::T) {
    let ks: [complex64] = [0, 1, 2, 3]
    let mutable m = ({any: integer})::new()
    for (i, k) in ks {
        m[k] = i
    }
    if m.length() != ks.length() {
        t.errorf("want %d elements, got %d", ks.length(), m.length())
    }
    function() {
        for k in ks {
            defer m.remove(k)
        }
    }()
    if m.length() != 0 {
        t.errorf("want 0 elements, got %d", m.length())
    }
}

//go:linkname test_increment_after_delete_value_int runtime.TestIncrementAfterDeleteValueInt
// test_increment_after_delete_value_int and other test Issue 25936.
// Value types int, int32, int64 are affected. Value type string
// works as expected.
export function test_increment_after_delete_value_int(mutable t: &testing::T) {
    const KEY1 = 12
    const KEY2 = 13
    let mutable m = ({integer: integer})::new()
    m[KEY1] = 99
    m.remove(KEY1)
    m[KEY2] += 1
    {
        let n2 = m[KEY2]
        if n2 != 1 {
            t.errorf("incremented 0 to %d", n2)
        }
    }
}

//go:linkname test_increment_after_delete_value_int32 runtime.TestIncrementAfterDeleteValueInt32
export function test_increment_after_delete_value_int32(mutable t: &testing::T) {
    const KEY1 = 12
    const KEY2 = 13
    let mutable m = ({integer: int32})::new()
    m[KEY1] = 99
    m.remove(KEY1)
    m[KEY2] += 1
    {
        let n2 = m[KEY2]
        if n2 != 1 {
            t.errorf("incremented 0 to %d", n2)
        }
    }
}

//go:linkname test_increment_after_delete_value_int64 runtime.TestIncrementAfterDeleteValueInt64
export function test_increment_after_delete_value_int64(mutable t: &testing::T) {
    const KEY1 = 12
    const KEY2 = 13
    let mutable m = ({integer: int64})::new()
    m[KEY1] = 99
    m.remove(KEY1)
    m[KEY2] += 1
    {
        let n2 = m[KEY2]
        if n2 != 1 {
            t.errorf("incremented 0 to %d", n2)
        }
    }
}

//go:linkname test_increment_after_delete_key_string_value_int runtime.TestIncrementAfterDeleteKeyStringValueInt
export function test_increment_after_delete_key_string_value_int(mutable t: &testing::T) {
    const KEY1 = ""
    const KEY2 = "x"
    let mutable m = ({string: integer})::new()
    m[KEY1] = 99
    m.remove(KEY1)
    m[KEY2] += 1
    {
        let n2 = m[KEY2]
        if n2 != 1 {
            t.errorf("incremented 0 to %d", n2)
        }
    }
}

//go:linkname test_increment_after_delete_key_value_string runtime.TestIncrementAfterDeleteKeyValueString
export function test_increment_after_delete_key_value_string(mutable t: &testing::T) {
    const KEY1 = ""
    const KEY2 = "x"
    let mutable m = ({string: string})::new()
    m[KEY1] = "99"
    m.remove(KEY1)
    m[KEY2] += "1"
    {
        let n2 = m[KEY2]
        if n2 != "1" {
            t.errorf("appended '1' to empty (nil) string, got %s", n2)
        }
    }
}

//go:linkname test_increment_after_bulk_clear_key_string_value_int runtime.TestIncrementAfterBulkClearKeyStringValueInt
// test_increment_after_bulk_clear_key_string_value_int tests that map bulk
// deletion (mapclear) still works as expected. Note that it was not
// affected by Issue 25936.
export function test_increment_after_bulk_clear_key_string_value_int(mutable t: &testing::T) {
    const KEY1 = ""
    const KEY2 = "x"
    let mutable m = ({string: integer})::new()
    m[KEY1] = 99
    for k in m.keys() {
        m.remove(k)
    }
    m[KEY2] += 1
    {
        let n2 = m[KEY2]
        if n2 != 1 {
            t.errorf("incremented 0 to %d", n2)
        }
    }
}

type CanString = integer

export function (c: CanString).string() -> string {
    return fmt::sprintf("%d", c as integer)
}

//go:linkname test_map_interface_key runtime.TestMapInterfaceKey
export function test_map_interface_key(t: &testing::T) {
    // Test all the special cases in runtime.typehash.
    struct GrabBag {
        f32: float32,
        f64: float,
        c64: complex32,
        c128: complex64,
        s: string,
        i0: any,
        i1: interface { function string() -> string },
        a: [string; 4],
    }
    let mutable m = ({any: boolean})::new()
    {
        let mutable i = 0
        while i < 1000 {
            m[i] = true
            i += 1
        }
    }
    m[GrabBag { f32: 1.0 }] = true
    if not m[GrabBag { f32: 1.0 }] {
        panic("f32 not found")
    }
    m[GrabBag { f64: 1.0 }] = true
    if not m[GrabBag { f64: 1.0 }] {
        panic("f64 not found")
    }
    m[GrabBag { c64: 1.0i }] = true
    if not m[GrabBag { c64: 1.0i }] {
        panic("c64 not found")
    }
    m[GrabBag { c128: 1.0i }] = true
    if not m[GrabBag { c128: 1.0i }] {
        panic("c128 not found")
    }
    m[GrabBag { s: "foo" }] = true
    if not m[GrabBag { s: "foo" }] {
        panic("string not found")
    }
    m[GrabBag { i0: "foo" }] = true
    if not m[GrabBag { i0: "foo" }] {
        panic("interface{} not found")
    }
    m[GrabBag { i1: 5 as CanString }] = true
    if not m[GrabBag { i1: 5 as CanString }] {
        panic("interface{String() string} not found")
    }
    m[GrabBag { a: ([string; 4]) { "foo", "bar", "baz", "bop" } }] = true
    if not m[GrabBag { a: ([string; 4]) { "foo", "bar", "baz", "bop" } }] {
        panic("array not found")
    }
}

struct PanicStructKey {
    sli: [integer],
}

export function (p: PanicStructKey).string() -> string {
    return "panic"
}

struct StructKey {}

export function (StructKey).string() -> string {
    return "structKey"
}

//go:linkname test_empty_map_with_interface_key runtime.TestEmptyMapWithInterfaceKey
export function test_empty_map_with_interface_key(mutable t: &testing::T) {
    let b: boolean = false
    let i: integer = 0
    let i8: int8 = 0
    let i16: int16 = 0
    let i32: int32 = 0
    let i64: int64 = 0
    let ui: uint = 0
    let ui8: uint8 = 0
    let ui16: uint16 = 0
    let ui32: uint32 = 0
    let ui64: uint64 = 0
    let uipt: uintptr = 0
    let f32: float32 = 0.0
    let f64: float = 0.0
    let c64: complex32 = 0.0
    let c128: complex64 = 0.0
    let a: [string; 4] = ([string; 4])::zero()
    let s: string = ""
    let p: &integer = nil
    let up: unsafe::Pointer = nil
    let ch: Channel<integer> = nil
    let i0: any = nil
    let i1: interface { function string() -> string } = nil
    let struct_key = StructKey {}
    let i0_panic: any = nil as [integer]
    let i1_panic: interface { function string() -> string } = PanicStructKey {}
    let panic_struct_key = PanicStructKey {}
    let sli: [integer] = nil
    let me = ({any: struct {}})::new()
    let mi = ({interface { function string() -> string }: struct {}})::new()
    let must_not_panic = function(f: () -> unit) {
        f()
    }
    let must_panic = function(f: () -> unit) {
        defer function() {
            let r = recover()
            if r == nil {
                t.errorf("didn't panic")
            }
        }()
        f()
    }
    must_not_panic(function() {
        _ = me[b]
    })
    must_not_panic(function() {
        _ = me[i]
    })
    must_not_panic(function() {
        _ = me[i8]
    })
    must_not_panic(function() {
        _ = me[i16]
    })
    must_not_panic(function() {
        _ = me[i32]
    })
    must_not_panic(function() {
        _ = me[i64]
    })
    must_not_panic(function() {
        _ = me[ui]
    })
    must_not_panic(function() {
        _ = me[ui8]
    })
    must_not_panic(function() {
        _ = me[ui16]
    })
    must_not_panic(function() {
        _ = me[ui32]
    })
    must_not_panic(function() {
        _ = me[ui64]
    })
    must_not_panic(function() {
        _ = me[uipt]
    })
    must_not_panic(function() {
        _ = me[f32]
    })
    must_not_panic(function() {
        _ = me[f64]
    })
    must_not_panic(function() {
        _ = me[c64]
    })
    must_not_panic(function() {
        _ = me[c128]
    })
    must_not_panic(function() {
        _ = me[a]
    })
    must_not_panic(function() {
        _ = me[s]
    })
    must_not_panic(function() {
        _ = me[p]
    })
    must_not_panic(function() {
        _ = me[up]
    })
    must_not_panic(function() {
        _ = me[ch]
    })
    must_not_panic(function() {
        _ = me[i0]
    })
    must_not_panic(function() {
        _ = me[i1]
    })
    must_not_panic(function() {
        _ = me[struct_key]
    })
    must_panic(function() {
        _ = me[i0_panic]
    })
    must_panic(function() {
        _ = me[i1_panic]
    })
    must_panic(function() {
        _ = me[panic_struct_key]
    })
    must_panic(function() {
        _ = me[sli]
    })
    must_panic(function() {
        _ = me[me]
    })
    must_not_panic(function() {
        _ = mi[struct_key]
    })
    must_panic(function() {
        _ = mi[panic_struct_key]
    })
}

//go:linkname compute_hash runtime.computeHash
function compute_hash() -> uintptr {
    let mutable v = struct {}
    return runtime::mem_hash((&v) as unsafe::Pointer, 0, unsafe::sizeof(v))
}

//go:linkname subprocess_hash runtime.subprocessHash
function subprocess_hash(mutable t: &testing::T, env: string) -> uintptr {
    t.helper()
    let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::executable(t), "-test.run=^TestMemHashGlobalSeed$"))
    cmd.env = cmd.env.appending("GO_TEST_SUBPROCESS_HASH=1")
    if env != "" {
        cmd.env = cmd.env.appending(env)
    }
    let (out, mutable err) = cmd.output()
    if err != nil {
        t.fatalf("cmd.Output got err %v want nil", err)
    }
    let s = strings::trim_space(out as string)
    let mutable h: uint64 = 0
    (h, err) = strconv::parse_uint(s, 10, 64)
    if err != nil {
        t.fatalf("Parse output %q got err %v want nil", s, err)
    }
    return h as uintptr
}

//go:linkname test_mem_hash_global_seed runtime.TestMemHashGlobalSeed
// memhash has unique per-process seeds, so hashes should differ across
// processes.
// Regression test for https://go.dev/issue/66885.
export function test_mem_hash_global_seed(mutable t: &testing::T) {
    if os::getenv("GO_TEST_SUBPROCESS_HASH") != "" {
        fmt::println(compute_hash())
        os::exit(0)
        return
    }
    testenv::must_have_exec(t)
    t.run("aes", function(mutable t: &testing::T) {
        if not (*runtime::use_aeshash) {
            t.skip("No AES")
        }
        let h1 = subprocess_hash(t, "")
        t.logf("%d", h1)
        let h2 = subprocess_hash(t, "")
        t.logf("%d", h2)
        let h3 = subprocess_hash(t, "")
        t.logf("%d", h3)
        if h1 == h2 and h2 == h3 {
            t.errorf("got duplicate hash %d want unique", h1)
        }
    })
    t.run("noaes", function(mutable t: &testing::T) {
        let mutable env = ""
        if *runtime::use_aeshash {
            env = "GODEBUG=cpu.aes=off"
        }
        let h1 = subprocess_hash(t, env)
        t.logf("%d", h1)
        let h2 = subprocess_hash(t, env)
        t.logf("%d", h2)
        let h3 = subprocess_hash(t, env)
        t.logf("%d", h3)
        if h1 == h2 and h2 == h3 {
            t.errorf("got duplicate hash %d want unique", h1)
        }
    })
}

//go:linkname test_map_iter_delete_replace runtime.TestMapIterDeleteReplace
export function test_map_iter_delete_replace(mutable t: &testing::T) {
    let mutable inc = 1
    if testing::short() {
        inc = 100
    }
    {
        let mutable i = 0
        while i < 10000 {
            t.run(fmt::sprint(i), function(mutable t: &testing::T) {
                let mutable m = ({integer: boolean})::new()
                for j in 0..<i {
                    m[j] = false
                }
                for k in m.keys() {
                    m.remove(k)
                    m[k] = true
                }
                for (k, v) in m {
                    if not v {
                        t.errorf("m[%d] got false want true", k)
                    }
                }
            })
            i += inc
        }
    }
}

//go:linkname test_hmap_size runtime.TestHmapSize
export function test_hmap_size(mutable t: &testing::T) {
    let want_size = (2 * 8 + 4 * goarch::PTR_SIZE) as uintptr
    let got_size = unsafe::sizeof(maps::Map {})
    if got_size != want_size {
        t.errorf("sizeof(maps.Map{})==%d, want %d", got_size, want_size)
    }
}

//go:linkname test_group_size_zero runtime.TestGroupSizeZero
// See also reflect_test.TestGroupSizeZero.
export function test_group_size_zero(mutable t: &testing::T) {
    let m: {struct {}: struct {}} = nil
    let m_typ = abi::type_of(m)
    let mutable mt = m_typ as unsafe::Pointer as &abi::MapType
    if mt.group.size() <= 8 {
        t.errorf("Group size got %d want >8", mt.group.size())
    }
}

//go:linkname test_map_iter_order runtime.TestMapIterOrder
export function test_map_iter_order(mutable t: &testing::T) {
    let sizes = [3, 7, 9, 15]
    for n in sizes {
        {
            let mutable i = 0
            while i < 1000 {
                let mutable m = ({integer: boolean})::new()
                {
                    let mutable i = 0
                    while i < n {
                        m[i] = true
                        i += 1
                    }
                }
                let ord = function() -> [integer] {
                    let mutable s: [integer] = nil
                    for key in m.keys() {
                        s = s.appending(key)
                    }
                    return s
                }
                let first = ord()
                let mutable ok = false
                {
                    let mutable try = 0
                    while try < 100 {
                        if not slices::equal(first, ord()) {
                            ok = true
                            break
                        }
                        try += 1
                    }
                }
                if not ok {
                    t.errorf("Map with n=%d elements had consistent iteration order: %v", n, first)
                    break
                }
                i += 1
            }
        }
    }
}
