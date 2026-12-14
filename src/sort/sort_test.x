// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/sort_test.go
module sort_test

import cmp
import fmt
import internal.testenv
import math
import math.rand.v2 as rand
import slices
import sort as .
import strconv
import strings
import testing

let ints: [integer; 13] = [74, 59, 238, -784, 9845, 959, 905, 0, 0, 42, 7586, -5467984, 7586]

let float64s: [float; 14] = [
    74.3, 59.0, math::inf(1), 238.2, -784.0, 2.3, math::nan(), math::nan(), math::inf(-1),
    9845.768, -959.7485, 905, 7.8, 7.8
]

let strings_data: [string; 8] = ["", "Hello", "foo", "bar", "foo", "f00", "%*&^*&^&", "***"]

export function test_sort_int_slice(mutable t: &testing::T) {
    let data = ints
    let a = data[0..] as IntSlice
    sort(a)
    if not is_sorted(a) {
        t.common.errorf("sorted %v", ints)
        t.common.errorf("   got %v", data)
    }
}

export function test_sort_float64_slice(mutable t: &testing::T) {
    let data = float64s
    let a = data[0..] as Float64Slice
    sort(a)
    if not is_sorted(a) {
        t.common.errorf("sorted %v", float64s)
        t.common.errorf("   got %v", data)
    }
}

// Compare Sort with slices.Sort sorting a float64 slice containing NaNs.
export function test_sort_float64s_compare_slices_sort(mutable t: &testing::T) {
    let slice1 = slices::clone(float64s[..])
    let slice2 = slices::clone(float64s[..])
    sort(slice1 as Float64Slice)
    slices::sort(slice2)
    if not slices::equal_func(slice1, slice2, function(a: float, b: float) -> boolean {
        return cmp::compare(a, b) == 0
    }) {
        t.common.errorf("mismatch between Sort and slices.Sort: got %v, want %v", slice1, slice2)
    }
}

export function test_sort_string_slice(mutable t: &testing::T) {
    let data = strings_data
    let a = data[0..] as StringSlice
    sort(a)
    if not is_sorted(a) {
        t.common.errorf("sorted %v", strings_data)
        t.common.errorf("   got %v", data)
    }
}

export function test_ints(mutable t: &testing::T) {
    let data = ints
    ints(data[0..])
    if not ints_are_sorted(data[0..]) {
        t.common.errorf("sorted %v", ints)
        t.common.errorf("   got %v", data)
    }
}

export function test_float64s(mutable t: &testing::T) {
    let data = float64s
    float64s(data[0..])
    if not float64s_are_sorted(data[0..]) {
        t.common.errorf("sorted %v", float64s)
        t.common.errorf("   got %v", data)
    }
}

export function test_strings(mutable t: &testing::T) {
    let data = strings_data
    strings(data[0..])
    if not strings_are_sorted(data[0..]) {
        t.common.errorf("sorted %v", strings_data)
        t.common.errorf("   got %v", data)
    }
}

export function test_slice(mutable t: &testing::T) {
    let data = strings_data
    slice(data[..], function(i: integer, j: integer) -> boolean {
        return data[i] < data[j]
    })
    if not slice_is_sorted(data[..], function(i: integer, j: integer) -> boolean {
        return data[i] < data[j]
    }) {
        t.common.errorf("sorted %v", strings_data)
        t.common.errorf("   got %v", data)
    }
}

export function test_sort_large_random(mutable t: &testing::T) {
    let mutable n = 1000000
    if testing::short() {
        n /= 100
    }
    let mutable data = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < data.length() {
            data[i] = rand::int_n(100)
            i += 1
        }
    }
    if ints_are_sorted(data) {
        t.common.fatalf("terrible rand.rand")
    }
    ints(data)
    if not ints_are_sorted(data) {
        t.common.errorf("sort didn't sort - 1M ints")
    }
}

export function test_reverse_sort_int_slice(mutable t: &testing::T) {
    let data = ints
    let data1 = ints
    let a = data[0..] as IntSlice
    sort(a)
    let r = data1[0..] as IntSlice
    sort(reverse(r))
    {
        let mutable i = 0
        while i < data.length() {
            if a[i] != r[data.length() - 1 - i] {
                t.common.errorf("reverse sort didn't sort")
            }
            if i > data.length() / 2 {
                break
            }
            i += 1
        }
    }
}

export function test_break_patterns(t: &testing::T) {
    let mutable data = ([integer])::with_length(30)
    for i in 0..<data.length() {
        data[i] = 10
    }
    data[data.length() / 4 * 1] = 0
    data[data.length() / 4 * 2] = 1
    data[data.length() / 4 * 3] = 2
    sort(data as IntSlice)
}

export function test_reverse_range(mutable t: &testing::T) {
    let data = [1, 2, 3, 4, 5, 6, 7]
    reverse_range(data as IntSlice, 0, data.length())
    {
        let mutable i = data.length() - 1
        while i > 0 {
            if data[i] > data[i - 1] {
                t.common.fatalf("reverseRange didn't work")
            }
            i -= 1
        }
    }
    let data1 = [1, 2, 3, 4, 5, 6, 7]
    let data2 = [1, 2, 5, 4, 3, 6, 7]
    reverse_range(data1 as IntSlice, 2, 5)
    for (i, v) in data1 {
        if v != data2[i] {
            t.common.fatalf("reverseRange didn't work")
        }
    }
}

struct NonDeterministicTestingData {
    r: &rand::Rand,
}

export function (t: &NonDeterministicTestingData).len() -> integer {
    return 500
}

export function (mutable t: &NonDeterministicTestingData).less(i: integer, j: integer) -> boolean {
    if i < 0 or j < 0 or i >= t.len() or j >= t.len() {
        panic("nondeterministic comparison out of bounds")
    }
    return t.r.float32() < 0.5
}

export function (mutable t: &NonDeterministicTestingData).swap(i: integer, j: integer) {
    if i < 0 or j < 0 or i >= t.len() or j >= t.len() {
        panic("nondeterministic comparison out of bounds")
    }
}

export function test_non_deterministic_comparison(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.error(r)
            }
        }
    }()
    let td = &NonDeterministicTestingData { r: rand::new(rand::new_pcg(0, 0)) }
    {
        let mutable i = 0
        while i < 10 {
            sort(td)
            i += 1
        }
    }
}

export function benchmark_sort_string1_k(mutable b: &testing::B) {
    b.stop_timer()
    let mutable unsorted = ([string])::with_length(1 << 10)
    for i in 0..<unsorted.length() {
        unsorted[i] = strconv::itoa(i ^ 0x2cc)
    }
    let data = ([string])::with_length(unsorted.length())
    {
        let mutable i = 0
        while i < b.n {
            data.copy_from(unsorted)
            b.start_timer()
            strings(data)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_string1_k_slice(mutable b: &testing::B) {
    b.stop_timer()
    let mutable unsorted = ([string])::with_length(1 << 10)
    for i in 0..<unsorted.length() {
        unsorted[i] = strconv::itoa(i ^ 0x2cc)
    }
    let data = ([string])::with_length(unsorted.length())
    {
        let mutable i = 0
        while i < b.n {
            data.copy_from(unsorted)
            b.start_timer()
            slice(data, function(i: integer, j: integer) -> boolean {
                return data[i] < data[j]
            })
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_stable_string1_k(mutable b: &testing::B) {
    b.stop_timer()
    let mutable unsorted = ([string])::with_length(1 << 10)
    for i in 0..<unsorted.length() {
        unsorted[i] = strconv::itoa(i ^ 0x2cc)
    }
    let data = ([string])::with_length(unsorted.length())
    {
        let mutable i = 0
        while i < b.n {
            data.copy_from(unsorted)
            b.start_timer()
            stable(data as StringSlice)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_int1_k(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 10)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = i ^ 0x2cc
                    i += 1
                }
            }
            b.start_timer()
            ints(data)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_int1_k_sorted(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 10)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = i
                    i += 1
                }
            }
            b.start_timer()
            ints(data)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_int1_k_reversed(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 10)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = data.length() - i
                    i += 1
                }
            }
            b.start_timer()
            ints(data)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_int1_k_mod8(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 10)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = i % 8
                    i += 1
                }
            }
            b.start_timer()
            ints(data)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_stable_int1_k(mutable b: &testing::B) {
    b.stop_timer()
    let mutable unsorted = ([integer])::with_length(1 << 10)
    for i in 0..<unsorted.length() {
        unsorted[i] = i ^ 0x2cc
    }
    let data = ([integer])::with_length(unsorted.length())
    {
        let mutable i = 0
        while i < b.n {
            data.copy_from(unsorted)
            b.start_timer()
            stable(data as IntSlice)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_stable_int1_k_slice(mutable b: &testing::B) {
    b.stop_timer()
    let mutable unsorted = ([integer])::with_length(1 << 10)
    for i in 0..<unsorted.length() {
        unsorted[i] = i ^ 0x2cc
    }
    let data = ([integer])::with_length(unsorted.length())
    {
        let mutable i = 0
        while i < b.n {
            data.copy_from(unsorted)
            b.start_timer()
            slice_stable(data, function(i: integer, j: integer) -> boolean {
                return data[i] < data[j]
            })
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_int64_k(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 16)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = i ^ 0xcccc
                    i += 1
                }
            }
            b.start_timer()
            ints(data)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_sort_int64_k_slice(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 16)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = i ^ 0xcccc
                    i += 1
                }
            }
            b.start_timer()
            slice(data, function(i: integer, j: integer) -> boolean {
                return data[i] < data[j]
            })
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_stable_int64_k(mutable b: &testing::B) {
    b.stop_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable data = ([integer])::with_length(1 << 16)
            {
                let mutable i = 0
                while i < data.length() {
                    data[i] = i ^ 0xcccc
                    i += 1
                }
            }
            b.start_timer()
            stable(data as IntSlice)
            b.stop_timer()
            i += 1
        }
    }
}

const SAWTOOTH = 0

const RAND = 1

const STAGGER = 2

const PLATEAU = 3

const SHUFFLE = 4

const N_DIST = 5

const COPY = 0

const REVERSE = 1

const REVERSE_FIRST_HALF = 2

const REVERSE_SECOND_HALF = 3

const SORTED = 4

const DITHER = 5

const N_MODE = 6

struct TestingData {
    desc: string,
    t: &testing::T,
    data: [integer],
    maxswap: integer,
    ncmp: integer,
    nswap: integer,
}

export function (d: &TestingData).len() -> integer {
    return d.data.length()
}

export function (mutable d: &TestingData).less(i: integer, j: integer) -> boolean {
    d.ncmp += 1
    return d.data[i] < d.data[j]
}

export function (mutable d: &TestingData).swap(i: integer, j: integer) {
    if d.nswap >= d.maxswap {
        d.t.common.fatalf("%s: used %d swaps sorting slice of %d", d.desc, d.nswap, d.data.length())
    }
    d.nswap += 1
    (d.data[i], d.data[j]) = (d.data[j], d.data[i])
}

function lg(n: integer) -> integer {
    let mutable i = 0
    while 1 << (i as uint) < n {
        i += 1
    }
    return i
}

function test_bentley_mc_ilroy(mutable t: &testing::T, sort: (Interface) -> unit, maxswap: (integer) -> integer) {
    let mutable sizes = [100, 1023, 1024, 1025]
    if testing::short() {
        sizes = [100, 127, 128, 129]
    }
    let dists = ["sawtooth", "rand", "stagger", "plateau", "shuffle"]
    let modes = ["copy", "reverse", "reverse1", "reverse2", "sort", "dither"]
    let tmp1: [integer; 1025] = ([integer; 1025])::zero()
    let tmp2: [integer; 1025] = ([integer; 1025])::zero()
    for n in sizes {
        {
            let mutable m = 1
            while m < 2 * n {
                {
                    let mutable dist = 0
                    while dist < N_DIST {
                        let mutable j = 0
                        let mutable k = 1
                        let mutable data = tmp1[0..<n]
                        {
                            let mutable i = 0
                            while i < n {
                                when dist is {
                                    SAWTOOTH => {
                                        data[i] = i % m
                                    }
                                    RAND => {
                                        data[i] = rand::int_n(m)
                                    }
                                    STAGGER => {
                                        data[i] = (i * m + i) % n
                                    }
                                    PLATEAU => {
                                        data[i] = min(i, m)
                                    }
                                    SHUFFLE => {
                                        if rand::int_n(m) != 0 {
                                            j += 2
                                            data[i] = j
                                        } else {
                                            k += 2
                                            data[i] = k
                                        }
                                    }
                                }
                                i += 1
                            }
                        }
                        let mutable mdata = tmp2[0..<n]
                        {
                            let mutable mode = 0
                            while mode < N_MODE {
                                when mode is {
                                    COPY => {
                                        {
                                            let mutable i = 0
                                            while i < n {
                                                mdata[i] = data[i]
                                                i += 1
                                            }
                                        }
                                    }
                                    REVERSE => {
                                        {
                                            let mutable i = 0
                                            while i < n {
                                                mdata[i] = data[n - i - 1]
                                                i += 1
                                            }
                                        }
                                    }
                                    REVERSE_FIRST_HALF => {
                                        {
                                            let mutable i = 0
                                            while i < n / 2 {
                                                mdata[i] = data[n / 2 - i - 1]
                                                i += 1
                                            }
                                        }
                                        {
                                            let mutable i = n / 2
                                            while i < n {
                                                mdata[i] = data[i]
                                                i += 1
                                            }
                                        }
                                    }
                                    REVERSE_SECOND_HALF => {
                                        {
                                            let mutable i = 0
                                            while i < n / 2 {
                                                mdata[i] = data[i]
                                                i += 1
                                            }
                                        }
                                        {
                                            let mutable i = n / 2
                                            while i < n {
                                                mdata[i] = data[n - (i - n / 2) - 1]
                                                i += 1
                                            }
                                        }
                                    }
                                    SORTED => {
                                        {
                                            let mutable i = 0
                                            while i < n {
                                                mdata[i] = data[i]
                                                i += 1
                                            }
                                        }
                                        ints(mdata)
                                    }
                                    DITHER => {
                                        {
                                            let mutable i = 0
                                            while i < n {
                                                mdata[i] = data[i] + i % 5
                                                i += 1
                                            }
                                        }
                                    }
                                }
                                let desc = fmt::sprintf("n=%d m=%d dist=%s mode=%s", n, m, dists[dist], modes[mode])
                                let d = &TestingData { desc: desc, t: t, data: mdata[0..<n], maxswap: maxswap(n) }
                                sort(d)
                                if not ints_are_sorted(mdata) {
                                    t.common.fatalf("%s: ints not sorted\n\t%v", desc, mdata)
                                }
                                mode += 1
                            }
                        }
                        dist += 1
                    }
                }
                m *= 2
            }
        }
    }
}

export function test_sort_bm(t: &testing::T) {
    test_bentley_mc_ilroy(t, sort, function(n: integer) -> integer {
        return n * lg(n) * 12 / 10
    })
}

export function test_heapsort_bm(t: &testing::T) {
    test_bentley_mc_ilroy(t, heapsort, function(n: integer) -> integer {
        return n * lg(n) * 12 / 10
    })
}

export function test_stable_bm(t: &testing::T) {
    test_bentley_mc_ilroy(t, stable, function(n: integer) -> integer {
        return n * lg(n) * lg(n) / 3
    })
}

// This is based on the "antiquicksort" implementation by M. Douglas McIlroy.
// See https://www.cs.dartmouth.edu/~doug/mdmspe.pdf for more info.
struct AdversaryTestingData {
    t: &testing::T,
    data: [integer],
    maxcmp: integer,
    ncmp: integer,
    nsolid: integer,
    candidate: integer,
    gas: integer,
}

export function (d: &AdversaryTestingData).len() -> integer {
    return d.data.length()
}

export function (mutable d: &AdversaryTestingData).less(i: integer, j: integer) -> boolean {
    if d.ncmp >= d.maxcmp {
        d.t.common.fatalf("used %d comparisons sorting adversary data with size %d", d.ncmp, d.data.length())
    }
    d.ncmp += 1
    if d.data[i] == d.gas and d.data[j] == d.gas {
        if i == d.candidate {
            d.data[i] = d.nsolid
            d.nsolid += 1
        } else {
            d.data[j] = d.nsolid
            d.nsolid += 1
        }
    }
    if d.data[i] == d.gas {
        d.candidate = i
    } else if d.data[j] == d.gas {
        d.candidate = j
    }
    return d.data[i] < d.data[j]
}

export function (mutable d: &AdversaryTestingData).swap(i: integer, j: integer) {
    (d.data[i], d.data[j]) = (d.data[j], d.data[i])
}

function new_adversary_testing_data(t: &testing::T, size: integer, maxcmp: integer) -> &AdversaryTestingData {
    let gas = size - 1
    let mutable data = ([integer])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            data[i] = gas
            i += 1
        }
    }
    return &AdversaryTestingData { t: t, data: data, maxcmp: maxcmp, gas: gas }
}

export function test_adversary(mutable t: &testing::T) {
    const SIZE = 10000
    let maxcmp = SIZE * lg(SIZE) * 4
    let d = new_adversary_testing_data(t, SIZE, maxcmp)
    sort(d)
    for (i, v) in d.data {
        if v != i {
            t.common.fatalf("adversary data not fully sorted")
        }
    }
}

export function test_stable_ints(mutable t: &testing::T) {
    let data = ints
    stable(data[0..] as IntSlice)
    if not ints_are_sorted(data[0..]) {
        t.common.errorf("nsorted %v\n   got %v", ints, data)
    }
}

type IntPairs = [struct { a: integer, b: integer }]

// IntPairs compare on a only.
export function (d: IntPairs).len() -> integer {
    return d.length()
}

export function (d: IntPairs).less(i: integer, j: integer) -> boolean {
    return d[i].a < d[j].a
}

export function (mutable d: IntPairs).swap(i: integer, j: integer) {
    (d[i], d[j]) = (d[j], d[i])
}

// Record initial order in B.
function (mutable d: IntPairs).init_b() {
    for i in 0..<d.length() {
        d[i].b = i
    }
}

// InOrder checks if a-equal elements were not reordered.
function (d: IntPairs).in_order() -> boolean {
    let mutable last_a = -1
    let mutable last_b = 0
    {
        let mutable i = 0
        while i < d.length() {
            if last_a != d[i].a {
                last_a = d[i].a
                last_b = d[i].b
                i += 1
                continue
            }
            if d[i].b <= last_b {
                return false
            }
            last_b = d[i].b
            i += 1
        }
    }
    return true
}

export function test_stability(mutable t: &testing::T) {
    let mutable n = 100000
    let mutable m = 1000
    if testing::short() {
        (n, m) = (1000, 100)
    }
    let mutable data = IntPairs::with_length(n)
    {
        let mutable i = 0
        while i < data.length() {
            data[i].a = rand::int_n(m)
            i += 1
        }
    }
    if is_sorted(data) {
        t.common.fatalf("terrible rand.rand")
    }
    data.init_b()
    stable(data)
    if not is_sorted(data) {
        t.common.errorf("Stable didn't sort %d ints", n)
    }
    if not data.in_order() {
        t.common.errorf("Stable wasn't stable on %d ints", n)
    }
    data.init_b()
    stable(data)
    if not is_sorted(data) {
        t.common.errorf("Stable shuffled sorted %d ints (order)", n)
    }
    if not data.in_order() {
        t.common.errorf("Stable shuffled sorted %d ints (stability)", n)
    }
    {
        let mutable i = 0
        while i < data.length() {
            data[i].a = data.length() - i
            i += 1
        }
    }
    data.init_b()
    stable(data)
    if not is_sorted(data) {
        t.common.errorf("Stable didn't sort %d ints", n)
    }
    if not data.in_order() {
        t.common.errorf("Stable wasn't stable on %d ints", n)
    }
}

let count_ops_sizes = [1e2, 3e2, 1e3, 3e3, 1e4, 3e4, 1e5, 3e5, 1e6]

function count_ops(mutable t: &testing::T, algo: (Interface) -> unit, name: string) {
    let mutable sizes = count_ops_sizes
    if testing::short() {
        sizes = sizes[..<5]
    }
    if not testing::verbose() {
        t.common.skip("Counting skipped as non-verbose mode.")
    }
    for n in sizes {
        let mutable td = TestingData { desc: name, t: t, data: ([integer])::with_length(n), maxswap: (1 << 31) - 1 }
        {
            let mutable i = 0
            while i < n {
                td.data[i] = rand::int_n(n / 5)
                i += 1
            }
        }
        algo(&td)
        t.common.logf("%s %8d elements: %11d Swap, %10d Less", name, n, td.nswap, td.ncmp)
    }
}

export function test_count_stable_ops(t: &testing::T) {
    count_ops(t, stable, "Stable")
}

export function test_count_sort_ops(t: &testing::T) {
    count_ops(t, sort, "Sort  ")
}

function bench(mutable b: &testing::B, size: integer, algo: (Interface) -> unit, name: string) {
    if strings::has_suffix(testenv::builder(), "-race") and size > 1e4 {
        b.common.skip("skipping slow benchmark on race builder")
    }
    b.stop_timer()
    let mutable data = IntPairs::with_length(size)
    let mutable x = ~(0 as uint32)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable n = size - 3
                while n <= size + 3 {
                    {
                        let mutable i = 0
                        while i < data.length() {
                            x += x
                            x ^= 1
                            if x as int32 < 0 {
                                x ^= 0x88888eef
                            }
                            data[i].a = (x % ((n / 5) as uint32)) as integer
                            i += 1
                        }
                    }
                    data.init_b()
                    b.start_timer()
                    algo(data)
                    b.stop_timer()
                    if not is_sorted(data) {
                        b.common.errorf("%s did not sort %d ints", name, n)
                    }
                    if name == "Stable" and not data.in_order() {
                        b.common.errorf("%s unstable on %d ints", name, n)
                    }
                    n += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_sort1e2(b: &testing::B) {
    bench(b, 1e2, sort, "Sort")
}

export function benchmark_stable1e2(b: &testing::B) {
    bench(b, 1e2, stable, "Stable")
}

export function benchmark_sort1e4(b: &testing::B) {
    bench(b, 1e4, sort, "Sort")
}

export function benchmark_stable1e4(b: &testing::B) {
    bench(b, 1e4, stable, "Stable")
}

export function benchmark_sort1e6(b: &testing::B) {
    bench(b, 1e6, sort, "Sort")
}

export function benchmark_stable1e6(b: &testing::B) {
    bench(b, 1e6, stable, "Stable")
}
