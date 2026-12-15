// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/slices/sort_benchmark_test.x
module slices_test

import cmp
import fmt
import slices
import strings
import testing

export function benchmark_binary_search_floats(mutable b: &testing::B) {
    for size in (([integer]) { 16, 32, 64, 128, 512, 1024 }) {
        b.run(fmt::sprintf("Size%d", size), function(mutable b: &testing::B) {
            let mutable floats = ([float])::with_length(size)
            for i in 0..<floats.length() {
                floats[i] = i as float
            }
            let midpoint = floats.length() / 2
            let needle = (floats[midpoint] + floats[midpoint + 1]) / 2
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    (_, _) = slices::binary_search(floats, needle)
                    i += 1
                }
            }
        })
    }
}

struct MyStruct {
    a: string,
    b: string,
    c: string,
    d: string,
    n: integer,
}

export function benchmark_binary_search_func_struct(mutable b: &testing::B) {
    for size in (([integer]) { 16, 32, 64, 128, 512, 1024 }) {
        b.run(fmt::sprintf("Size%d", size), function(mutable b: &testing::B) {
            let mutable structs = ([&MyStruct])::with_length(size)
            for i in 0..<structs.length() {
                structs[i] = &MyStruct { n: i }
            }
            let midpoint = structs.length() / 2
            let needle = &MyStruct { n: (structs[midpoint].n + structs[midpoint + 1].n) / 2 }
            let cmp_func = function(a: &MyStruct, b: &MyStruct) -> integer {
                return a.n - b.n
            }
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    (_, _) = slices::binary_search_func(structs, needle, cmp_func)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_sort_func_struct(mutable b: &testing::B) {
    for size in (([integer]) { 16, 32, 64, 128, 512, 1024 }) {
        b.run(fmt::sprintf("Size%d", size), function(mutable b: &testing::B) {
            let mutable structs = ([&MyStruct])::with_length(size)
            for i in 0..<structs.length() {
                structs[i] = &MyStruct { a: fmt::sprintf("string%d", i % 10), n: i * 11 % size }
            }
            let cmp_func = function(a: &MyStruct, b: &MyStruct) -> integer {
                {
                    let n = strings::compare(a.a, b.a)
                    if n != 0 {
                        return n
                    }
                }
                return cmp::compare(a.n, b.n)
            }
            slices::sort_func(structs, cmp_func)
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    slices::sort_func(structs, function(a: &MyStruct, b: &MyStruct) -> integer {
                        return cmp_func(b, a)
                    })
                    slices::sort_func(structs, cmp_func)
                    i += 1
                }
            }
        })
    }
}
