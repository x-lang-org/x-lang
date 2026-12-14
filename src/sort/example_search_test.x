// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/example_search_test.go
module sort_test

import fmt
import sort
import strings

// This example demonstrates searching a list sorted in ascending order.
export function example_search() {
    let a = [1, 3, 6, 10, 15, 21, 28, 36, 45, 55]
    let x = 6
    let i = sort::search(a.length(), function(i: integer) -> boolean {
        return a[i] >= x
    })
    if i < a.length() and a[i] == x {
        fmt::printf("found %d at index %d in %v\n", x, i, a)
    } else {
        fmt::printf("%d not found in %v\n", x, a)
    }
}

// This example demonstrates searching a list sorted in descending order.
// The approach is the same as searching a list in ascending order,
// but with the condition inverted.
export function example_search_descending_order() {
    let a = [55, 45, 36, 28, 21, 15, 10, 6, 3, 1]
    let x = 6
    let i = sort::search(a.length(), function(i: integer) -> boolean {
        return a[i] <= x
    })
    if i < a.length() and a[i] == x {
        fmt::printf("found %d at index %d in %v\n", x, i, a)
    } else {
        fmt::printf("%d not found in %v\n", x, a)
    }
}

// This example demonstrates finding a string in a list sorted in ascending order.
export function example_find() {
    let a = ["apple", "banana", "lemon", "mango", "pear", "strawberry"]
    for x in ["banana", "orange"] {
        let (i, found) = sort::find(a.length(), function(i: integer) -> integer {
            return strings::compare(x, a[i])
        })
        if found {
            fmt::printf("found %s at index %d\n", x, i)
        } else {
            fmt::printf("%s not found, would insert at %d\n", x, i)
        }
    }
}

// This example demonstrates searching for float64 in a list sorted in ascending order.
export function example_search_float64s() {
    let a = [1.0, 2.0, 3.3, 4.6, 6.1, 7.2, 8.0]
    let mutable x = 2.0
    let mutable i = sort::search_float64s(a, x)
    fmt::printf("found %g at index %d in %v\n", x, i, a)
    x = 0.5
    i = sort::search_float64s(a, x)
    fmt::printf("%g not found, can be inserted at index %d in %v\n", x, i, a)
}

// This example demonstrates searching for int in a list sorted in ascending order.
export function example_search_ints() {
    let a = [1, 2, 3, 4, 6, 7, 8]
    let mutable x = 2
    let mutable i = sort::search_ints(a, x)
    fmt::printf("found %d at index %d in %v\n", x, i, a)
    x = 5
    i = sort::search_ints(a, x)
    fmt::printf("%d not found, can be inserted at index %d in %v\n", x, i, a)
}

// This example demonstrates searching for string in a list sorted in ascending order.
export function example_search_strings() {
    let a = ["apple", "banana", "cherry", "date", "fig", "grape"]
    let mutable x = "banana"
    let mutable i = sort::search_strings(a, x)
    fmt::printf("found %s at index %d in %v\n", x, i, a)
    x = "coconut"
    i = sort::search_strings(a, x)
    fmt::printf("%s not found, can be inserted at index %d in %v\n", x, i, a)
}
