// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/example_test.go
module sort_test

import fmt
import math
import sort

export function example_ints() {
    let s = [5, 2, 6, 3, 1, 4]
    sort::ints(s)
    fmt::println(s)
}

export function example_ints_are_sorted() {
    let mutable s = [1, 2, 3, 4, 5, 6]
    fmt::println(sort::ints_are_sorted(s))
    s = [6, 5, 4, 3, 2, 1]
    fmt::println(sort::ints_are_sorted(s))
    s = [3, 2, 4, 1, 5]
    fmt::println(sort::ints_are_sorted(s))
}

export function example_float64s() {
    let mutable s = [5.2, -1.3, 0.7, -3.8, 2.6]
    sort::float64s(s)
    fmt::println(s)
    s = [math::inf(1), math::nan(), math::inf(-1), 0.0]
    sort::float64s(s)
    fmt::println(s)
}

export function example_float64s_are_sorted() {
    let mutable s = [0.7, 1.3, 2.6, 3.8, 5.2]
    fmt::println(sort::float64s_are_sorted(s))
    s = [5.2, 3.8, 2.6, 1.3, 0.7]
    fmt::println(sort::float64s_are_sorted(s))
    s = [5.2, 1.3, 0.7, 3.8, 2.6]
    fmt::println(sort::float64s_are_sorted(s))
}

export function example_reverse() {
    let s = [5, 2, 6, 3, 1, 4]
    sort::sort(sort::reverse(s as sort::IntSlice))
    fmt::println(s)
}

export function example_slice() {
    let people: [struct { export name: string, export age: integer }] = [struct { export name: string, export age: integer } { name: "Gopher", age: 7 }, struct { export name: string, export age: integer } { name: "Alice", age: 55 }, struct { export name: string, export age: integer } { name: "Vera", age: 24 }, struct { export name: string, export age: integer } { name: "Bob", age: 75 }]
    sort::slice(people, function(i: integer, j: integer) -> boolean {
        return people[i].name < people[j].name
    })
    fmt::println("By name:", people)
    sort::slice(people, function(i: integer, j: integer) -> boolean {
        return people[i].age < people[j].age
    })
    fmt::println("By age:", people)
}

export function example_slice_is_sorted() {
    let numbers = [1, 2, 3, 4, 5, 6]
    let is_sorted_asc = sort::slice_is_sorted(numbers, function(i: integer, j: integer) -> boolean {
        return numbers[i] < numbers[j]
    })
    fmt::printf("%v sorted ascending: %t\n", numbers, is_sorted_asc)
    let numbers_desc = [6, 5, 4, 3, 2, 1]
    let is_sorted_desc = sort::slice_is_sorted(numbers_desc, function(i: integer, j: integer) -> boolean {
        return numbers_desc[i] > numbers_desc[j]
    })
    fmt::printf("%v sorted descending: %t\n", numbers, is_sorted_desc)
    let unsorted_numbers = [1, 3, 2, 4, 5]
    let is_sorted_unsorted = sort::slice_is_sorted(unsorted_numbers, function(i: integer, j: integer) -> boolean {
        return unsorted_numbers[i] < unsorted_numbers[j]
    })
    fmt::printf("%v unsorted slice sorted: %t\n", unsorted_numbers, is_sorted_unsorted)
}

export function example_slice_stable() {
    let people: [struct { export name: string, export age: integer }] = [
        struct { export name: string, export age: integer } { name: "Alice", age: 25 },
        struct { export name: string, export age: integer } { name: "Elizabeth", age: 75 },
        struct { export name: string, export age: integer } { name: "Alice", age: 75 },
        struct { export name: string, export age: integer } { name: "Bob", age: 75 },
        struct { export name: string, export age: integer } { name: "Alice", age: 75 },
        struct { export name: string, export age: integer } { name: "Bob", age: 25 },
        struct { export name: string, export age: integer } { name: "Colin", age: 25 },
        struct { export name: string, export age: integer } { name: "Elizabeth", age: 25 }
    ]
    sort::slice_stable(people, function(i: integer, j: integer) -> boolean {
        return people[i].name < people[j].name
    })
    fmt::println("By name:", people)
    sort::slice_stable(people, function(i: integer, j: integer) -> boolean {
        return people[i].age < people[j].age
    })
    fmt::println("By age,name:", people)
}

export function example_strings() {
    let s = ["Go", "Bravo", "Gopher", "Alpha", "Grin", "Delta"]
    sort::strings(s)
    fmt::println(s)
}
