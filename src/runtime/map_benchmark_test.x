// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/map_benchmark_test.go
module runtime_test

import encoding.binary
import flag
import fmt
import math.rand
import runtime
import slices
import strconv
import strings
import testing
import unsafe

let mapbench = flag::bool_val("mapbench", false, "enable the full set of map benchmark variants")

const SIZE = 10

//go:linkname benchmark_hash_string_speed runtime.BenchmarkHashStringSpeed
export function benchmark_hash_string_speed(mutable b: &testing::B) {
    let mutable strings = ([string])::with_length(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            strings[i] = fmt::sprintf("string#%d", i)
            i += 1
        }
    }
    let mutable sum = 0
    let mutable m = ({string: integer})::with_capacity(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            m[strings[i]] = 0
            i += 1
        }
    }
    let mutable idx = 0
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sum += m[strings[idx]]
            idx += 1
            if idx == SIZE {
                idx = 0
            }
            i += 1
        }
    }
}

type Chunk = [byte; 17]

//go:linkname benchmark_hash_bytes_speed runtime.BenchmarkHashBytesSpeed
export function benchmark_hash_bytes_speed(mutable b: &testing::B) {
    let mutable chunks: [Chunk; SIZE] = ([Chunk; 10])::zero()
    {
        let mutable i = 0
        while i < SIZE {
            chunks[i][0] = i as byte
            i += 1
        }
    }
    let mutable m = ({Chunk: integer})::with_capacity(SIZE)
    for (i, c) in chunks {
        m[c] = i
    }
    let mutable idx = 0
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            if m[chunks[idx]] != idx {
                b.error("bad map entry for chunk")
            }
            idx += 1
            if idx == SIZE {
                idx = 0
            }
            i += 1
        }
    }
}

//go:linkname benchmark_hash_int32_speed runtime.BenchmarkHashInt32Speed
export function benchmark_hash_int32_speed(mutable b: &testing::B) {
    let mutable ints = ([int32])::with_length(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            ints[i] = i as int32
            i += 1
        }
    }
    let mutable sum = 0
    let mutable m = ({int32: integer})::with_capacity(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            m[ints[i]] = 0
            i += 1
        }
    }
    let mutable idx = 0
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sum += m[ints[idx]]
            idx += 1
            if idx == SIZE {
                idx = 0
            }
            i += 1
        }
    }
}

//go:linkname benchmark_hash_int64_speed runtime.BenchmarkHashInt64Speed
export function benchmark_hash_int64_speed(mutable b: &testing::B) {
    let mutable ints = ([int64])::with_length(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            ints[i] = i as int64
            i += 1
        }
    }
    let mutable sum = 0
    let mutable m = ({int64: integer})::with_capacity(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            m[ints[i]] = 0
            i += 1
        }
    }
    let mutable idx = 0
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sum += m[ints[idx]]
            idx += 1
            if idx == SIZE {
                idx = 0
            }
            i += 1
        }
    }
}

//go:linkname benchmark_hash_string_array_speed runtime.BenchmarkHashStringArraySpeed
export function benchmark_hash_string_array_speed(mutable b: &testing::B) {
    let mutable stringpairs = ([[string; 2]])::with_length(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            {
                let mutable j = 0
                while j < 2 {
                    stringpairs[i][j] = fmt::sprintf("string#%d/%d", i, j)
                    j += 1
                }
            }
            i += 1
        }
    }
    let mutable sum = 0
    let mutable m = ({[string; 2]: integer})::with_capacity(SIZE)
    {
        let mutable i = 0
        while i < SIZE {
            m[stringpairs[i]] = 0
            i += 1
        }
    }
    let mutable idx = 0
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sum += m[stringpairs[idx]]
            idx += 1
            if idx == SIZE {
                idx = 0
            }
            i += 1
        }
    }
}

//go:linkname benchmark_meg_map runtime.BenchmarkMegMap
export function benchmark_meg_map(mutable b: &testing::B) {
    let mutable m = ({string: boolean})::new()
    {
        let mutable suffix = 'A'
        while suffix <= 'G' {
            m[strings::repeat("X", (1 << 20) - 1) + fmt::sprint(suffix)] = true
            suffix += 1
        }
    }
    let key = strings::repeat("X", (1 << 20) - 1) + "k"
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_meg_one_map runtime.BenchmarkMegOneMap
export function benchmark_meg_one_map(mutable b: &testing::B) {
    let mutable m = ({string: boolean})::new()
    m[strings::repeat("X", 1 << 20)] = true
    let key = strings::repeat("Y", 1 << 20)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_meg_eq_map runtime.BenchmarkMegEqMap
export function benchmark_meg_eq_map(mutable b: &testing::B) {
    let mutable m = ({string: boolean})::new()
    let key1 = strings::repeat("X", 1 << 20)
    let key2 = strings::repeat("X", 1 << 20)
    m[key1] = true
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = m[key2]
            i += 1
        }
    }
}

//go:linkname benchmark_meg_empty_map runtime.BenchmarkMegEmptyMap
export function benchmark_meg_empty_map(mutable b: &testing::B) {
    let m = ({string: boolean})::new()
    let key = strings::repeat("X", 1 << 20)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_meg_empty_map_with_interface_key runtime.BenchmarkMegEmptyMapWithInterfaceKey
export function benchmark_meg_empty_map_with_interface_key(mutable b: &testing::B) {
    let m = ({any: boolean})::new()
    let key = strings::repeat("X", 1 << 20)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_small_str_map runtime.BenchmarkSmallStrMap
export function benchmark_small_str_map(mutable b: &testing::B) {
    let mutable m = ({string: boolean})::new()
    {
        let mutable suffix = 'A'
        while suffix <= 'G' {
            m[fmt::sprint(suffix)] = true
            suffix += 1
        }
    }
    let key = "k"
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_map_string_keys_eight_16 runtime.BenchmarkMapStringKeysEight_16
export function benchmark_map_string_keys_eight_16(b: &testing::B) {
    benchmark_map_string_keys_eight(b, 16)
}

//go:linkname benchmark_map_string_keys_eight_32 runtime.BenchmarkMapStringKeysEight_32
export function benchmark_map_string_keys_eight_32(b: &testing::B) {
    benchmark_map_string_keys_eight(b, 32)
}

//go:linkname benchmark_map_string_keys_eight_64 runtime.BenchmarkMapStringKeysEight_64
export function benchmark_map_string_keys_eight_64(b: &testing::B) {
    benchmark_map_string_keys_eight(b, 64)
}

//go:linkname benchmark_map_string_keys_eight_128 runtime.BenchmarkMapStringKeysEight_128
export function benchmark_map_string_keys_eight_128(b: &testing::B) {
    benchmark_map_string_keys_eight(b, 128)
}

//go:linkname benchmark_map_string_keys_eight_256 runtime.BenchmarkMapStringKeysEight_256
export function benchmark_map_string_keys_eight_256(b: &testing::B) {
    benchmark_map_string_keys_eight(b, 256)
}

//go:linkname benchmark_map_string_keys_eight_1_m runtime.BenchmarkMapStringKeysEight_1M
export function benchmark_map_string_keys_eight_1_m(b: &testing::B) {
    benchmark_map_string_keys_eight(b, 1 << 20)
}

//go:linkname benchmark_map_string_keys_eight runtime.benchmarkMapStringKeysEight
function benchmark_map_string_keys_eight(mutable b: &testing::B, key_size: integer) {
    let mutable m = ({string: boolean})::new()
    {
        let mutable i = 0
        while i < 8 {
            m[strings::repeat("K", i + 1)] = true
            i += 1
        }
    }
    let key = strings::repeat("K", key_size)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            _ = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_map_first runtime.BenchmarkMapFirst
export function benchmark_map_first(mutable b: &testing::B) {
    {
        let mutable n = 1
        while n <= 16 {
            b.run(fmt::sprintf("%d", n), function(mutable b: &testing::B) {
                let mutable m = ({integer: boolean})::new()
                {
                    let mutable i = 0
                    while i < n {
                        m[i] = true
                        i += 1
                    }
                }
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = m[0]
                        i += 1
                    }
                }
            })
            n += 1
        }
    }
}

//go:linkname benchmark_map_mid runtime.BenchmarkMapMid
export function benchmark_map_mid(mutable b: &testing::B) {
    {
        let mutable n = 1
        while n <= 16 {
            b.run(fmt::sprintf("%d", n), function(mutable b: &testing::B) {
                let mutable m = ({integer: boolean})::new()
                {
                    let mutable i = 0
                    while i < n {
                        m[i] = true
                        i += 1
                    }
                }
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = m[n >> 1]
                        i += 1
                    }
                }
            })
            n += 1
        }
    }
}

//go:linkname benchmark_map_last runtime.BenchmarkMapLast
export function benchmark_map_last(mutable b: &testing::B) {
    {
        let mutable n = 1
        while n <= 16 {
            b.run(fmt::sprintf("%d", n), function(mutable b: &testing::B) {
                let mutable m = ({integer: boolean})::new()
                {
                    let mutable i = 0
                    while i < n {
                        m[i] = true
                        i += 1
                    }
                }
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = m[n - 1]
                        i += 1
                    }
                }
            })
            n += 1
        }
    }
}

//go:linkname cyclic_permutation runtime.cyclicPermutation
function cyclic_permutation(n: integer) -> [integer] {
    let p = rand::new(rand::new_source(1)).perm(n)
    let mutable inc = ([integer])::with_length(n)
    let mutable p_inv = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            inc[i] = (i + 1) % n
            p_inv[p[i]] = i
            i += 1
        }
    }
    let mutable res = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            res[i] = p_inv[inc[p[i]]]
            i += 1
        }
    }
    let mutable j = 0
    {
        let mutable i = 0
        while i < n - 1 {
            j = res[j]
            if j == 0 {
                panic("got back to 0 too early")
            }
            i += 1
        }
    }
    j = res[j]
    if j != 0 {
        panic("didn't get back to 0")
    }
    return res
}

//go:linkname benchmark_map_cycle runtime.BenchmarkMapCycle
export function benchmark_map_cycle(mutable b: &testing::B) {
    // Arrange map entries to be a permutation, so that
    // we hit all entries, and one lookup is data dependent
    // on the previous lookup.
    const N = 3127
    let p = cyclic_permutation(N)
    let mutable m = ({integer: integer})::new()
    {
        let mutable i = 0
        while i < N {
            m[i] = p[i]
            i += 1
        }
    }
    b.reset_timer()
    let mutable j = 0
    {
        let mutable i = 0
        while i < b.n {
            j = m[j]
            i += 1
        }
    }
    sink = j as uint64
}

//go:linkname benchmark_repeated_lookup runtime.benchmarkRepeatedLookup
// Accessing the same keys in a row.
function benchmark_repeated_lookup(mutable b: &testing::B, lookup_key_size: integer) {
    let mutable m = ({string: boolean})::new()
    {
        let mutable i = 0
        while i < 64 {
            m[fmt::sprintf("some key %d", i)] = true
            i += 1
        }
    }
    let base = strings::repeat("x", lookup_key_size - 1)
    let key1 = base + "1"
    let key2 = base + "2"
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n / 4 {
            _ = m[key1]
            _ = m[key1]
            _ = m[key2]
            _ = m[key2]
            i += 1
        }
    }
}

//go:linkname benchmark_repeated_lookup_str_map_key32 runtime.BenchmarkRepeatedLookupStrMapKey32
export function benchmark_repeated_lookup_str_map_key32(b: &testing::B) {
    benchmark_repeated_lookup(b, 32)
}

//go:linkname benchmark_repeated_lookup_str_map_key1_m runtime.BenchmarkRepeatedLookupStrMapKey1M
export function benchmark_repeated_lookup_str_map_key1_m(b: &testing::B) {
    benchmark_repeated_lookup(b, 1 << 20)
}

//go:linkname benchmark_make_map runtime.BenchmarkMakeMap
export function benchmark_make_map(mutable b: &testing::B) {
    b.run("[Byte]Byte", function(b: &testing::B) {
        let mutable m: {byte: byte} = nil
        {
            let mutable i = 0
            while i < b.n {
                m = ({byte: byte})::with_capacity(10)
                i += 1
            }
        }
        huge_sink = m
    })
    b.run("[Int]Int", function(b: &testing::B) {
        let mutable m: {integer: integer} = nil
        {
            let mutable i = 0
            while i < b.n {
                m = ({integer: integer})::with_capacity(10)
                i += 1
            }
        }
        huge_sink = m
    })
}

//go:linkname benchmark_new_empty_map runtime.BenchmarkNewEmptyMap
export function benchmark_new_empty_map(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            _ = ({integer: integer})::new()
            i += 1
        }
    }
}

//go:linkname benchmark_new_small_map runtime.BenchmarkNewSmallMap
export function benchmark_new_small_map(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let mutable m = ({integer: integer})::new()
            m[0] = 0
            m[1] = 1
            i += 1
        }
    }
}

//go:linkname benchmark_same_length_map runtime.BenchmarkSameLengthMap
export function benchmark_same_length_map(mutable b: &testing::B) {
    let mutable m = ({string: boolean})::new()
    let s1 = "foo" + strings::repeat("-", 100) + "bar"
    let s2 = "goo" + strings::repeat("-", 100) + "ber"
    m[s1] = true
    m[s2] = true
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            _ = m[s1]
            i += 1
        }
    }
}

//go:linkname benchmark_small_key_map runtime.BenchmarkSmallKeyMap
export function benchmark_small_key_map(b: &testing::B) {
    let mutable m = ({int16: boolean})::new()
    m[5] = true
    {
        let mutable i = 0
        while i < b.n {
            _ = m[5]
            i += 1
        }
    }
}

//go:linkname benchmark_map_populate runtime.BenchmarkMapPopulate
export function benchmark_map_populate(mutable b: &testing::B) {
    {
        let mutable size = 1
        while size < 1000000 {
            b.run(strconv::itoa(size), function(mutable b: &testing::B) {
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        let mutable m = ({integer: boolean})::new()
                        {
                            let mutable j = 0
                            while j < size {
                                m[j] = true
                                j += 1
                            }
                        }
                        i += 1
                    }
                }
            })
            size *= 10
        }
    }
}

export struct ComplexAlgKey {
    a: int64,
    b: int64,
    c: int64,
    _integer: integer,
    d: int32,
    _integer_1: integer,
    e: string,
    _integer_2: integer,
    f: int64,
    g: int64,
    h: int64,
}

//go:linkname benchmark_complex_alg_map runtime.BenchmarkComplexAlgMap
export function benchmark_complex_alg_map(b: &testing::B) {
    let mutable m = ({ComplexAlgKey: boolean})::new()
    let k = ComplexAlgKey {}
    m[k] = true
    {
        let mutable i = 0
        while i < b.n {
            _ = m[k]
            i += 1
        }
    }
}

//go:linkname benchmark_go_map_clear runtime.BenchmarkGoMapClear
export function benchmark_go_map_clear(mutable b: &testing::B) {
    b.run("Reflexive", function(mutable b: &testing::B) {
        {
            let mutable size = 1
            while size < 100000 {
                b.run(strconv::itoa(size), function(b: &testing::B) {
                    let mutable m = ({integer: integer})::with_capacity(size)
                    {
                        let mutable i = 0
                        while i < b.n {
                            m[0] = size
                            m.clear()
                            i += 1
                        }
                    }
                })
                size *= 10
            }
        }
    })
    b.run("NonReflexive", function(mutable b: &testing::B) {
        {
            let mutable size = 1
            while size < 100000 {
                b.run(strconv::itoa(size), function(b: &testing::B) {
                    let mutable m = ({float: integer})::with_capacity(size)
                    {
                        let mutable i = 0
                        while i < b.n {
                            m[1.0] = size
                            m.clear()
                            i += 1
                        }
                    }
                })
                size *= 10
            }
        }
    })
}

//go:linkname benchmark_map_string_conversion runtime.BenchmarkMapStringConversion
export function benchmark_map_string_conversion(mutable b: &testing::B) {
    for length in [32, 64] {
        b.run(strconv::itoa(length), function(mutable b: &testing::B) {
            let bytes = ([byte])::with_length(length)
            b.run("simple", function(mutable b: &testing::B) {
                b.report_allocs()
                let mutable m = ({string: integer})::new()
                m[bytes as string] = 0
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = m[bytes as string]
                        i += 1
                    }
                }
            })
            b.run("struct", function(mutable b: &testing::B) {
                b.report_allocs()
                struct Stringstruct {
                    s: string,
                }
                let mutable m = ({Stringstruct: integer})::new()
                m[Stringstruct { s: bytes as string }] = 0
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = m[Stringstruct { s: bytes as string }]
                        i += 1
                    }
                }
            })
            b.run("array", function(mutable b: &testing::B) {
                b.report_allocs()
                type Stringarray = [string; 1]
                let mutable m = ({Stringarray: integer})::new()
                m[Stringarray { bytes as string }] = 0
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = m[Stringarray { bytes as string }]
                        i += 1
                    }
                }
            })
        })
    }
}

//go:linkname bool_sink runtime.BoolSink
export let mutable bool_sink: boolean

//go:linkname benchmark_map_interface_string runtime.BenchmarkMapInterfaceString
export function benchmark_map_interface_string(mutable b: &testing::B) {
    let mutable m = ({any: boolean})::new()
    {
        let mutable i = 0
        while i < 100 {
            m[fmt::sprintf("%d", i)] = true
            i += 1
        }
    }
    let key = "A" as any
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bool_sink = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_map_interface_ptr runtime.BenchmarkMapInterfacePtr
export function benchmark_map_interface_ptr(mutable b: &testing::B) {
    let mutable m = ({any: boolean})::new()
    {
        let mutable i = 0
        while i < 100 {
            m[&i] = true
            i += 1
        }
    }
    let key = &integer::zero()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bool_sink = m[key]
            i += 1
        }
    }
}

//go:linkname hint_less_than8 runtime.hintLessThan8
let hint_less_than8 = 7

//go:linkname hint_greater_than8 runtime.hintGreaterThan8
let hint_greater_than8 = 32

//go:linkname benchmark_new_empty_map_hint_less_than8 runtime.BenchmarkNewEmptyMapHintLessThan8
export function benchmark_new_empty_map_hint_less_than8(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            _ = ({integer: integer})::with_capacity(hint_less_than8)
            i += 1
        }
    }
}

//go:linkname benchmark_new_empty_map_hint_greater_than8 runtime.BenchmarkNewEmptyMapHintGreaterThan8
export function benchmark_new_empty_map_hint_greater_than8(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            _ = ({integer: integer})::with_capacity(hint_greater_than8)
            i += 1
        }
    }
}

//go:linkname bench_sizes runtime.benchSizes
function bench_sizes(f: (&testing::B, integer) -> unit) -> (&testing::B) -> unit {
    let cases = [
        0, 6, 12, 18, 24, 30, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 1 << 16, 1 << 18, 1 << 20,
        1 << 22
    ]
    let by_default = { 6: true, 64: true, 1 << 16: true }
    return function(mutable b: &testing::B) {
        for n in cases {
            b.run("len=" + strconv::itoa(n), function(mutable b: &testing::B) {
                if not (*mapbench) and not by_default[n] {
                    b.skip("Skipped because -mapbench=false")
                }
                f(b, n)
            })
        }
    }
}

//go:linkname small_bench_sizes runtime.smallBenchSizes
function small_bench_sizes(f: (&testing::B, integer) -> unit) -> (&testing::B) -> unit {
    return function(mutable b: &testing::B) {
        {
            let mutable n = 1
            while n <= 8 {
                b.run("len=" + strconv::itoa(n), function(b: &testing::B) {
                    f(b, n)
                })
                n += 1
            }
        }
    }
}

// A 16 byte type.
type SmallType = [byte; 16]

// A 512 byte type.
type MediumType = [byte; 1 << 9]

// A 4KiB type.
type BigType = [byte; 1 << 12]

interface MapBenchmarkKeyType = int32 | int64 | string | SmallType | MediumType | BigType | &int32

interface MapBenchmarkElemType = MapBenchmarkKeyType | [int32]

function gen_int_values<T: integer | int32 | int64>(start: integer, end: integer) -> [T] {
    let mutable vals = ([T])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            vals = vals.appending(i as T)
            i += 1
        }
    }
    return vals
}

//go:linkname gen_string_values runtime.genStringValues
function gen_string_values(start: integer, end: integer) -> [string] {
    let mutable vals = ([string])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            vals = vals.appending(strconv::itoa(i))
            i += 1
        }
    }
    return vals
}

//go:linkname gen_small_values runtime.genSmallValues
function gen_small_values(start: integer, end: integer) -> [SmallType] {
    let mutable vals = ([SmallType])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            let v: SmallType = SmallType::zero()
            binary::native_endian.put_uint64(v[..], i as uint64)
            vals = vals.appending(v)
            i += 1
        }
    }
    return vals
}

//go:linkname gen_medium_values runtime.genMediumValues
function gen_medium_values(start: integer, end: integer) -> [MediumType] {
    let mutable vals = ([MediumType])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            let v: MediumType = MediumType::zero()
            binary::native_endian.put_uint64(v[..], i as uint64)
            vals = vals.appending(v)
            i += 1
        }
    }
    return vals
}

//go:linkname gen_big_values runtime.genBigValues
function gen_big_values(start: integer, end: integer) -> [BigType] {
    let mutable vals = ([BigType])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            let v: BigType = BigType::zero()
            binary::native_endian.put_uint64(v[..], i as uint64)
            vals = vals.appending(v)
            i += 1
        }
    }
    return vals
}

function gen_ptr_values<T>(start: integer, end: integer) -> [&T] {
    let mutable vals = ([&T])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            let v = &T::zero()
            vals = vals.appending(v)
            i += 1
        }
    }
    return vals
}

function gen_int_slice_values<T: integer | int32 | int64>(start: integer, end: integer) -> [[T]] {
    let mutable vals = ([[T]])::with_capacity(end - start)
    {
        let mutable i = start
        while i < end {
            vals = vals.appending([i as T])
            i += 1
        }
    }
    return vals
}

function gen_values<T: MapBenchmarkElemType>(start: integer, end: integer) -> [T] {
    let t: T = T::zero()
    when t as any is {
        int32 => {
            return assert_as<[T]>(gen_int_values<int32>(start, end) as any)
        }
        int64 => {
            return assert_as<[T]>(gen_int_values<int64>(start, end) as any)
        }
        string => {
            return assert_as<[T]>(gen_string_values(start, end) as any)
        }
        SmallType => {
            return assert_as<[T]>(gen_small_values(start, end) as any)
        }
        MediumType => {
            return assert_as<[T]>(gen_medium_values(start, end) as any)
        }
        BigType => {
            return assert_as<[T]>(gen_big_values(start, end) as any)
        }
        &int32 => {
            return assert_as<[T]>(gen_ptr_values<int32>(start, end) as any)
        }
        [int32] => {
            return assert_as<[T]>(gen_int_slice_values<int32>(start, end) as any)
        }
        _ => {
            panic("unreachable")
        }
    }
}

// Avoid inlining to force a heap allocation.
//go:noinline
function new_sink<T: MapBenchmarkElemType>() -> &T {
    return &T::zero()
}

// Return a new maps filled with keys and elems. Both slices must be the same length.
function fill_map<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(keys: [K], elems: [E]) -> {K: E} {
    let mutable m = ({K: E})::with_capacity(keys.length())
    for i in 0..<keys.length() {
        m[keys[i]] = elems[i]
    }
    return m
}

//go:linkname iter_count runtime.iterCount
function iter_count(b: &testing::B, n: integer) -> integer {
    if n == 0 {
        return b.n
    }
    return b.n / n
}

function check_alloc_size<K, E>(mutable b: &testing::B, n: integer) {
    let k: K = K::zero()
    let mutable size = (n as uint64) * (unsafe::sizeof(k) as uint64)
    let e: E = E::zero()
    size += (n as uint64) * (unsafe::sizeof(e) as uint64)
    if size >= 1 << 30 {
        b.skipf("Total key+elem size %d exceeds 1GiB", size)
    }
}

function benchmark_map_iter_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let m = fill_map(k, e)
    let iterations = iter_count(b, n)
    let mutable sink_k = new_sink<K>()
    let mutable sink_e = new_sink<E>()
    b.reset_timer()
    {
        let mutable i = 0
        while i < iterations {
            for (k, e) in m {
                *sink_k = k
                *sink_e = e
            }
            i += 1
        }
    }
}

//go:linkname benchmark_map_iter runtime.BenchmarkMapIter
export function benchmark_map_iter(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_iter_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_iter_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_iter_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_iter_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_iter_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_iter_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_iter_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_iter_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_iter_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_iter_inner<int32, &int32>))
}

function benchmark_map_iter_low_load_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    let k = gen_values<K>(0, 1)
    let e = gen_values<E>(0, 1)
    let mutable m = ({K: E})::with_capacity(n)
    for i in 0..<k.length() {
        m[k[i]] = e[i]
    }
    let iterations = iter_count(b, n)
    let mutable sink_k = new_sink<K>()
    let mutable sink_e = new_sink<E>()
    b.reset_timer()
    {
        let mutable i = 0
        while i < iterations {
            for (k, e) in m {
                *sink_k = k
                *sink_e = e
            }
            i += 1
        }
    }
}

//go:linkname benchmark_map_iter_low_load runtime.BenchmarkMapIterLowLoad
export function benchmark_map_iter_low_load(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_iter_low_load_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_iter_low_load_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_iter_low_load_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_iter_low_load_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_iter_low_load_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_iter_low_load_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_iter_low_load_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_iter_low_load_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_iter_low_load_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_iter_low_load_inner<int32, &int32>))
}

function benchmark_map_access_hit_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't access empty map")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let m = fill_map(k, e)
    let mutable sink = new_sink<E>()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            *sink = m[k[i % n]]
            i += 1
        }
    }
}

//go:linkname benchmark_map_access_hit runtime.BenchmarkMapAccessHit
export function benchmark_map_access_hit(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_access_hit_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_access_hit_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_access_hit_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_access_hit_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_access_hit_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_access_hit_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_access_hit_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_access_hit_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_access_hit_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_access_hit_inner<int32, &int32>))
}

//go:linkname sink_ok runtime.sinkOK
let mutable sink_ok: boolean

function benchmark_map_access_miss_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, mutable n: integer) {
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let m = fill_map(k, e)
    if n == 0 {
        n = 1
    }
    let w = gen_values<K>(n, 2 * n)
    b.reset_timer()
    let mutable ok: boolean = false
    {
        let mutable i = 0
        while i < b.n {
            (_, ok) = m[w[i % n]]
            i += 1
        }
    }
    sink_ok = ok
}

//go:linkname benchmark_map_access_miss runtime.BenchmarkMapAccessMiss
export function benchmark_map_access_miss(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_access_miss_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_access_miss_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_access_miss_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_access_miss_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_access_miss_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_access_miss_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_access_miss_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_access_miss_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_access_miss_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_access_miss_inner<int32, &int32>))
}

// Assign to a key that already exists.
function benchmark_map_assign_exists_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't assign to existing keys in empty map")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let mutable m = fill_map(k, e)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m[k[i % n]] = e[i % n]
            i += 1
        }
    }
}

//go:linkname benchmark_map_assign_exists runtime.BenchmarkMapAssignExists
export function benchmark_map_assign_exists(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_assign_exists_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_assign_exists_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_assign_exists_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_assign_exists_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_assign_exists_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_assign_exists_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_assign_exists_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_assign_exists_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_assign_exists_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_assign_exists_inner<int32, &int32>))
}

// Fill a map of size n with no hint. Time is per-key. A new map is created
// every n assignments.
// TODO(prattmic): Results don't make much sense if b.N < n.
// TODO(prattmic): Measure distribution of assign time to reveal the grow
// latency.
function benchmark_map_assign_fill_no_hint_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't create empty map via assignment")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    b.reset_timer()
    let mutable m: {K: E} = nil
    {
        let mutable i = 0
        while i < b.n {
            if i % n == 0 {
                m = ({K: E})::new()
            }
            m[k[i % n]] = e[i % n]
            i += 1
        }
    }
}

//go:linkname benchmark_map_assign_fill_no_hint runtime.BenchmarkMapAssignFillNoHint
export function benchmark_map_assign_fill_no_hint(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_assign_fill_no_hint_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_assign_fill_no_hint_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_assign_fill_no_hint_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_assign_fill_no_hint_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_assign_fill_no_hint_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_assign_fill_no_hint_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_assign_fill_no_hint_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_assign_fill_no_hint_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_assign_fill_no_hint_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_assign_fill_no_hint_inner<int32, &int32>))
}

// Identical to benchmarkMapAssignFillNoHint, but additionally measures the
// latency of each mapassign to report tail latency due to map grow.
function benchmark_map_assign_grow_latency_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't create empty map via assignment")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let mutable sample = ([int64])::with_length(b.n)
    b.reset_timer()
    let mutable m: {K: E} = nil
    {
        let mutable i = 0
        while i < b.n {
            if i % n == 0 {
                m = ({K: E})::new()
            }
            let start = runtime::nanotime()
            m[k[i % n]] = e[i % n]
            let end = runtime::nanotime()
            sample[i] = end - start
            i += 1
        }
    }
    b.stop_timer()
    slices::sort(sample)
    b.report_metric(sample[((sample.length() as float) * 0.5) as integer] as float, "p50-ns/op")
    b.report_metric(sample[((sample.length() as float) * 0.99) as integer] as float, "p99-ns/op")
    b.report_metric(sample[((sample.length() as float) * 0.999) as integer] as float, "p99.9-ns/op")
    b.report_metric(sample[((sample.length() as float) * 0.9999) as integer] as float, "p99.99-ns/op")
    b.report_metric(sample[sample.length() - 1] as float, "p100-ns/op")
}

//go:linkname benchmark_map_assign_grow_latency runtime.BenchmarkMapAssignGrowLatency
export function benchmark_map_assign_grow_latency(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_assign_grow_latency_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_assign_grow_latency_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_assign_grow_latency_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_assign_grow_latency_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_assign_grow_latency_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_assign_grow_latency_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_assign_grow_latency_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_assign_grow_latency_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_assign_grow_latency_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_assign_grow_latency_inner<int32, &int32>))
}

// Fill a map of size n with size hint. Time is per-key. A new map is created
// every n assignments.
// TODO(prattmic): Results don't make much sense if b.N < n.
function benchmark_map_assign_fill_hint_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't create empty map via assignment")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    b.reset_timer()
    let mutable m: {K: E} = nil
    {
        let mutable i = 0
        while i < b.n {
            if i % n == 0 {
                m = ({K: E})::with_capacity(n)
            }
            m[k[i % n]] = e[i % n]
            i += 1
        }
    }
}

//go:linkname benchmark_map_assign_fill_hint runtime.BenchmarkMapAssignFillHint
export function benchmark_map_assign_fill_hint(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_assign_fill_hint_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_assign_fill_hint_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_assign_fill_hint_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_assign_fill_hint_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_assign_fill_hint_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_assign_fill_hint_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_assign_fill_hint_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_assign_fill_hint_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_assign_fill_hint_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_assign_fill_hint_inner<int32, &int32>))
}

// Fill a map of size n, reusing the same map. Time is per-key. The map is
// cleared every n assignments.
// TODO(prattmic): Results don't make much sense if b.N < n.
function benchmark_map_assign_fill_clear_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't create empty map via assignment")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let mutable m = fill_map(k, e)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            if i % n == 0 {
                m.clear()
            }
            m[k[i % n]] = e[i % n]
            i += 1
        }
    }
}

//go:linkname benchmark_map_assign_fill_clear runtime.BenchmarkMapAssignFillClear
export function benchmark_map_assign_fill_clear(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_assign_fill_clear_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_assign_fill_clear_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_assign_fill_clear_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_assign_fill_clear_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_assign_fill_clear_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_assign_fill_clear_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_assign_fill_clear_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_assign_fill_clear_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_assign_fill_clear_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_assign_fill_clear_inner<int32, &int32>))
}

// Modify values using +=.
function benchmark_map_assign_addition_inner<K: MapBenchmarkKeyType, E: int32 | int64 | string>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't modify empty map via assignment")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let mutable m = fill_map(k, e)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m[k[i % n]] += e[i % n]
            i += 1
        }
    }
}

//go:linkname benchmark_map_assign_addition runtime.BenchmarkMapAssignAddition
export function benchmark_map_assign_addition(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_assign_addition_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_assign_addition_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_assign_addition_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_assign_addition_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_assign_addition_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_assign_addition_inner<BigType, int32>))
}

// Modify values append.
function benchmark_map_assign_append_inner<K: MapBenchmarkKeyType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't modify empty map via append")
    }
    check_alloc_size<K, [int32]>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<[int32]>(0, n)
    let mutable m = fill_map(k, e)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m[k[i % n]] = m[k[i % n]].appending(e[i % n][0])
            i += 1
        }
    }
}

//go:linkname benchmark_map_assign_append runtime.BenchmarkMapAssignAppend
export function benchmark_map_assign_append(mutable b: &testing::B) {
    b.run("Key=int32/Elem=[]int32", bench_sizes(benchmark_map_assign_append_inner<int32>))
    b.run("Key=int64/Elem=[]int32", bench_sizes(benchmark_map_assign_append_inner<int64>))
    b.run("Key=string/Elem=[]int32", bench_sizes(benchmark_map_assign_append_inner<string>))
}

function benchmark_map_delete_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't delete from empty map")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let mutable m = fill_map(k, e)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            if m.length() == 0 {
                for j in 0..<k.length() {
                    m[k[j]] = e[j]
                }
            }
            m.remove(k[i % n])
            i += 1
        }
    }
}

//go:linkname benchmark_map_delete runtime.BenchmarkMapDelete
export function benchmark_map_delete(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_delete_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_delete_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_delete_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_delete_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_delete_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_delete_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_delete_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_delete_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_delete_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_delete_inner<int32, &int32>))
}

// Use iterator to pop an element. We want this to be fast, see
// https://go.dev/issue/8412.
function benchmark_map_pop_inner<K: MapBenchmarkKeyType, E: MapBenchmarkElemType>(mutable b: &testing::B, n: integer) {
    if n == 0 {
        b.skip("can't delete from empty map")
    }
    check_alloc_size<K, E>(b, n)
    let k = gen_values<K>(0, n)
    let e = gen_values<E>(0, n)
    let mutable m = fill_map(k, e)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            if m.length() == 0 {
                for j in 0..<k.length() {
                    m[k[j]] = e[j]
                }
            }
            for key in m.keys() {
                m.remove(key)
                break
            }
            i += 1
        }
    }
}

//go:linkname benchmark_map_pop runtime.BenchmarkMapPop
export function benchmark_map_pop(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", bench_sizes(benchmark_map_pop_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", bench_sizes(benchmark_map_pop_inner<int64, int64>))
    b.run("Key=string/Elem=string", bench_sizes(benchmark_map_pop_inner<string, string>))
    b.run("Key=smallType/Elem=int32", bench_sizes(benchmark_map_pop_inner<SmallType, int32>))
    b.run("Key=mediumType/Elem=int32", bench_sizes(benchmark_map_pop_inner<MediumType, int32>))
    b.run("Key=bigType/Elem=int32", bench_sizes(benchmark_map_pop_inner<BigType, int32>))
    b.run("Key=bigType/Elem=bigType", bench_sizes(benchmark_map_pop_inner<BigType, BigType>))
    b.run("Key=int32/Elem=bigType", bench_sizes(benchmark_map_pop_inner<int32, BigType>))
    b.run("Key=*int32/Elem=int32", bench_sizes(benchmark_map_pop_inner<&int32, int32>))
    b.run("Key=int32/Elem=*int32", bench_sizes(benchmark_map_pop_inner<int32, &int32>))
}

//go:linkname benchmark_map_delete_large_key runtime.BenchmarkMapDeleteLargeKey
export function benchmark_map_delete_large_key(b: &testing::B) {
    let mutable m = ({string: integer})::new()
    for i in 0..<9 {
        m[fmt::sprintf("%d", i)] = i
    }
    let key = strings::repeat("*", 10000)
    for _ in 0..<b.n {
        m.remove(key)
    }
}

//go:linkname benchmark_map_small_access_hit runtime.BenchmarkMapSmallAccessHit
export function benchmark_map_small_access_hit(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", small_bench_sizes(benchmark_map_access_hit_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", small_bench_sizes(benchmark_map_access_hit_inner<int64, int64>))
    b.run("Key=string/Elem=string", small_bench_sizes(benchmark_map_access_hit_inner<string, string>))
    b.run("Key=smallType/Elem=int32", small_bench_sizes(benchmark_map_access_hit_inner<SmallType, int32>))
}

//go:linkname benchmark_map_small_access_miss runtime.BenchmarkMapSmallAccessMiss
export function benchmark_map_small_access_miss(mutable b: &testing::B) {
    b.run("Key=int32/Elem=int32", small_bench_sizes(benchmark_map_access_miss_inner<int32, int32>))
    b.run("Key=int64/Elem=int64", small_bench_sizes(benchmark_map_access_miss_inner<int64, int64>))
    b.run("Key=string/Elem=string", small_bench_sizes(benchmark_map_access_miss_inner<string, string>))
    b.run("Key=smallType/Elem=int32", small_bench_sizes(benchmark_map_access_miss_inner<SmallType, int32>))
}

function map_access_zero_benchmark<K: Comparable>(b: &testing::B) {
    let m: {K: uint64} = nil
    let key: K = K::zero()
    {
        let mutable i = 0
        while i < b.n {
            sink = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_map_access_zero runtime.BenchmarkMapAccessZero
export function benchmark_map_access_zero(mutable b: &testing::B) {
    b.run("Key=int64", map_access_zero_benchmark<int64>)
    b.run("Key=int32", map_access_zero_benchmark<int32>)
    b.run("Key=string", map_access_zero_benchmark<string>)
    b.run("Key=mediumType", map_access_zero_benchmark<MediumType>)
    b.run("Key=bigType", map_access_zero_benchmark<BigType>)
}

function map_access_empty_benchmark<K: MapBenchmarkKeyType>(b: &testing::B) {
    let mutable m = ({K: uint64})::new()
    for (i, v) in gen_values<K>(0, 1000) {
        m[v] = i as uint64
    }
    m.clear()
    let key: K = K::zero()
    {
        let mutable i = 0
        while i < b.n {
            sink = m[key]
            i += 1
        }
    }
}

//go:linkname benchmark_map_access_empty runtime.BenchmarkMapAccessEmpty
export function benchmark_map_access_empty(mutable b: &testing::B) {
    b.run("Key=int64", map_access_empty_benchmark<int64>)
    b.run("Key=int32", map_access_empty_benchmark<int32>)
    b.run("Key=string", map_access_empty_benchmark<string>)
    b.run("Key=mediumType", map_access_empty_benchmark<MediumType>)
    b.run("Key=bigType", map_access_empty_benchmark<BigType>)
}
