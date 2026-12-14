// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/sort_slices_benchmark_test.go
module sort_test

import math.rand.v2 as rand
import slices
import sort as .
import strconv
import strings as stringspkg
import testing

function make_random_ints(n: integer) -> [integer] {
    let mutable r = rand::new(rand::new_pcg(42, 0))
    let mutable ints = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            ints[i] = r.int_n(n)
            i += 1
        }
    }
    return ints
}

function make_sorted_ints(n: integer) -> [integer] {
    let mutable ints = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            ints[i] = i
            i += 1
        }
    }
    return ints
}

function make_sorted_strings(n: integer) -> [string] {
    let mutable x = ([string])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            x[i] = strconv::itoa(i)
            i += 1
        }
    }
    strings(x)
    return x
}

export const N = 100_000

export function benchmark_sort_ints(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ints = make_random_ints(N)
            b.start_timer()
            sort(ints as IntSlice)
            i += 1
        }
    }
}

export function benchmark_slices_sort_ints(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ints = make_random_ints(N)
            b.start_timer()
            slices::sort(ints)
            i += 1
        }
    }
}

export function benchmark_sort_is_sorted(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ints = make_sorted_ints(N)
            b.start_timer()
            is_sorted(ints as IntSlice)
            i += 1
        }
    }
}

export function benchmark_slices_is_sorted(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ints = make_sorted_ints(N)
            b.start_timer()
            _ = slices::is_sorted(ints)
            i += 1
        }
    }
}

// make_random_strings generates n random strings with alphabetic characters of
// varying lengths.
function make_random_strings(n: integer) -> [string] {
    let mutable r = rand::new(rand::new_pcg(42, 0))
    let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" as [character]
    let mutable ss = ([string])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            let mutable sb = stringspkg::Builder {}
            let slen = 2 + r.int_n(50)
            {
                let mutable j = 0
                while j < slen {
                    sb.write_rune(letters[r.int_n(letters.length())])
                    j += 1
                }
            }
            ss[i] = sb.string()
            i += 1
        }
    }
    return ss
}

export function benchmark_sort_strings(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ss = make_random_strings(N)
            b.start_timer()
            sort(ss as StringSlice)
            i += 1
        }
    }
}

export function benchmark_slices_sort_strings(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ss = make_random_strings(N)
            b.start_timer()
            slices::sort(ss)
            i += 1
        }
    }
}

export function benchmark_sort_strings_sorted(mutable b: &testing::B) {
    let ss = make_sorted_strings(N)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sort(ss as StringSlice)
            i += 1
        }
    }
}

export function benchmark_slices_sort_strings_sorted(mutable b: &testing::B) {
    let ss = make_sorted_strings(N)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            slices::sort(ss)
            i += 1
        }
    }
}

// These benchmarks compare sorting a slice of structs with sort.Sort vs.
// slices.SortFunc.
struct MyStruct {
    a: string,
    b: string,
    c: string,
    d: string,
    n: integer,
}

type MyStructs = [&MyStruct]

export function (s: MyStructs).len() -> integer {
    return s.length()
}

export function (s: MyStructs).less(i: integer, j: integer) -> boolean {
    return s[i].n < s[j].n
}

export function (mutable s: MyStructs).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

function make_random_structs(n: integer) -> MyStructs {
    let mutable r = rand::new(rand::new_pcg(42, 0))
    let mutable structs = ([&MyStruct])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            structs[i] = &MyStruct { n: r.int_n(n) }
            i += 1
        }
    }
    return structs
}

export function test_struct_sorts(mutable t: &testing::T) {
    let ss = make_random_structs(200)
    let mutable ss2 = ([&MyStruct])::with_length(ss.length())
    for i in 0..<ss.length() {
        ss2[i] = &MyStruct { n: ss[i].n }
    }
    sort(ss)
    slices::sort_func(ss2, function(a: &MyStruct, b: &MyStruct) -> integer {
        return a.n - b.n
    })
    for i in 0..<ss.length() {
        if *ss[i] != *ss2[i] {
            t.common.fatalf("ints2 mismatch at %d; %v != %v", i, *ss[i], *ss2[i])
        }
    }
}

export function benchmark_sort_structs(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ss = make_random_structs(N)
            b.start_timer()
            sort(ss)
            i += 1
        }
    }
}

export function benchmark_sort_func_structs(mutable b: &testing::B) {
    let cmp_func = function(a: &MyStruct, b: &MyStruct) -> integer {
        return a.n - b.n
    }
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let ss = make_random_structs(N)
            b.start_timer()
            slices::sort_func(ss, cmp_func)
            i += 1
        }
    }
}
