// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/maps/example_test.x
module maps_test

import fmt
import maps
import slices
import strings

export function example_clone() {
    let m1: {string: integer} = { "key": 1 }
    let mutable m2 = maps::clone(m1)
    m2["key"] = 100
    fmt::println(m1["key"])
    fmt::println(m2["key"])
    let m3: {string: [integer]} = { "key": [1, 2, 3] }
    let mutable m4 = maps::clone(m3)
    fmt::println(m4["key"][0])
    m4["key"][0] = 100
    fmt::println(m3["key"][0])
    fmt::println(m4["key"][0])
}

export function example_copy() {
    let m1: {string: integer} = { "one": 1, "two": 2 }
    let mutable m2: {string: integer} = { "one": 10 }
    maps::copy(m2, m1)
    fmt::println("m2 is:", m2)
    m2["one"] = 100
    fmt::println("m1 is:", m1)
    fmt::println("m2 is:", m2)
    let m3: {string: [integer]} = { "one": [1, 2, 3], "two": [4, 5, 6] }
    let mutable m4: {string: [integer]} = { "one": [7, 8, 9] }
    maps::copy(m4, m3)
    fmt::println("m4 is:", m4)
    m4["one"][0] = 100
    fmt::println("m3 is:", m3)
    fmt::println("m4 is:", m4)
}

export function example_delete_func() {
    let m: {string: integer} = { "one": 1, "two": 2, "three": 3, "four": 4 }
    maps::delete_func(m, function(k: string, v: integer) -> boolean {
        return v % 2 != 0
    })
    fmt::println(m)
}

export function example_equal() {
    let m1: {integer: string} = { 1: "one", 10: "Ten", 1000: "THOUSAND" }
    let m2: {integer: string} = { 1: "one", 10: "Ten", 1000: "THOUSAND" }
    let m3: {integer: string} = { 1: "one", 10: "ten", 1000: "thousand" }
    fmt::println(maps::equal(m1, m2))
    fmt::println(maps::equal(m1, m3))
}

export function example_equal_func() {
    let m1: {integer: string} = { 1: "one", 10: "Ten", 1000: "THOUSAND" }
    let m2: {integer: [byte]} = { 1: "One" as [byte], 10: "Ten" as [byte], 1000: "Thousand" as [byte] }
    let eq = maps::equal_func(m1, m2, function(v1: string, v2: [byte]) -> boolean {
        return strings::equal_fold(v1, v2 as string)
    })
    fmt::println(eq)
}

export function example_all() {
    let m1: {string: integer} = { "one": 1, "two": 2 }
    let m2: {string: integer} = { "one": 10 }
    maps::insert(m2, maps::all(m1))
    fmt::println("m2 is:", m2)
}

export function example_keys() {
    let m1: {integer: string} = { 1: "one", 10: "Ten", 1000: "THOUSAND" }
    let keys = slices::sorted(maps::keys(m1))
    fmt::println(keys)
}

export function example_values() {
    let m1: {integer: string} = { 1: "one", 10: "Ten", 1000: "THOUSAND" }
    let values = slices::sorted(maps::values(m1))
    fmt::println(values)
}

export function example_insert() {
    let m1: {integer: string} = { 1000: "THOUSAND" }
    let s1 = ["zero", "one", "two", "three"]
    maps::insert(m1, slices::all(s1))
    fmt::println("m1 is:", m1)
}

export function example_collect() {
    let s1 = ["zero", "one", "two", "three"]
    let m1 = maps::collect(slices::all(s1))
    fmt::println("m1 is:", m1)
}
