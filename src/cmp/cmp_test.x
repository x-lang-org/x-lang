// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmp/cmp_test.go
module cmp_test

import cmp
import fmt
import math
import slices
import sort
import strings
import testing
import unsafe

let mutable negzero = math::copysign(0, -1)

let nonnilptr: uintptr = (&negzero) as unsafe::Pointer as uintptr

let nilptr: uintptr = nil as unsafe::Pointer as uintptr

let tests: [struct { x: any, y: any, compare: integer }] = [
    struct { x: any, y: any, compare: integer } { x: 1, y: 2, compare: -1 },
    struct { x: any, y: any, compare: integer } { x: 1, y: 1, compare: 0 },
    struct { x: any, y: any, compare: integer } { x: 2, y: 1, compare: +1 },
    struct { x: any, y: any, compare: integer } { x: "a", y: "aa", compare: -1 },
    struct { x: any, y: any, compare: integer } { x: "a", y: "a", compare: 0 },
    struct { x: any, y: any, compare: integer } { x: "aa", y: "a", compare: +1 },
    struct { x: any, y: any, compare: integer } { x: 1.0, y: 1.1, compare: -1 },
    struct { x: any, y: any, compare: integer } { x: 1.1, y: 1.1, compare: 0 },
    struct { x: any, y: any, compare: integer } { x: 1.1, y: 1.0, compare: +1 },
    struct { x: any, y: any, compare: integer } { x: math::inf(1), y: math::inf(1), compare: 0 },
    struct { x: any, y: any, compare: integer } { x: math::inf(-1), y: math::inf(-1), compare: 0 },
    struct { x: any, y: any, compare: integer } { x: math::inf(-1), y: 1.0, compare: -1 },
    struct { x: any, y: any, compare: integer } { x: 1.0, y: math::inf(-1), compare: +1 },
    struct { x: any, y: any, compare: integer } { x: math::inf(1), y: 1.0, compare: +1 },
    struct { x: any, y: any, compare: integer } { x: 1.0, y: math::inf(1), compare: -1 },
    struct { x: any, y: any, compare: integer } { x: math::nan(), y: math::nan(), compare: 0 },
    struct { x: any, y: any, compare: integer } { x: 0.0, y: math::nan(), compare: +1 },
    struct { x: any, y: any, compare: integer } { x: math::nan(), y: 0.0, compare: -1 },
    struct { x: any, y: any, compare: integer } { x: math::nan(), y: math::inf(-1), compare: -1 },
    struct { x: any, y: any, compare: integer } { x: math::inf(-1), y: math::nan(), compare: +1 },
    struct { x: any, y: any, compare: integer } { x: 0.0, y: 0.0, compare: 0 },
    struct { x: any, y: any, compare: integer } { x: negzero, y: negzero, compare: 0 },
    struct { x: any, y: any, compare: integer } { x: negzero, y: 0.0, compare: 0 },
    struct { x: any, y: any, compare: integer } { x: 0.0, y: negzero, compare: 0 },
    struct { x: any, y: any, compare: integer } { x: negzero, y: 1.0, compare: -1 },
    struct { x: any, y: any, compare: integer } { x: negzero, y: -1.0, compare: +1 },
    struct { x: any, y: any, compare: integer } { x: nilptr, y: nonnilptr, compare: -1 },
    struct { x: any, y: any, compare: integer } { x: nonnilptr, y: nilptr, compare: 1 },
    struct { x: any, y: any, compare: integer } { x: nonnilptr, y: nonnilptr, compare: 0 }
]

export function test_less(mutable t: &testing::T) {
    for test in tests {
        let mutable b: boolean = false
        when test.x is {
            integer => {
                b = cmp::less(assert_as<integer>(test.x), assert_as<integer>(test.y))
            }
            string => {
                b = cmp::less(assert_as<string>(test.x), assert_as<string>(test.y))
            }
            float => {
                b = cmp::less(assert_as<float>(test.x), assert_as<float>(test.y))
            }
            uintptr => {
                b = cmp::less(assert_as<uintptr>(test.x), assert_as<uintptr>(test.y))
            }
        }
        if b != (test.compare < 0) {
            t.common.errorf("Less(%v, %v) == %t, want %t", test.x, test.y, b, test.compare < 0)
        }
    }
}

export function test_compare(mutable t: &testing::T) {
    for test in tests {
        let mutable c: integer = 0
        when test.x is {
            integer => {
                c = cmp::compare(assert_as<integer>(test.x), assert_as<integer>(test.y))
            }
            string => {
                c = cmp::compare(assert_as<string>(test.x), assert_as<string>(test.y))
            }
            float => {
                c = cmp::compare(assert_as<float>(test.x), assert_as<float>(test.y))
            }
            uintptr => {
                c = cmp::compare(assert_as<uintptr>(test.x), assert_as<uintptr>(test.y))
            }
        }
        if c != test.compare {
            t.common.errorf("Compare(%v, %v) == %d, want %d", test.x, test.y, c, test.compare)
        }
    }
}

export function test_sort(mutable t: &testing::T) {
    let input = [1.0, 0.0, negzero, math::inf(1), math::inf(-1), math::nan()]
    sort::float64s(input)
    {
        let mutable i = 0
        while i < input.length() - 1 {
            if cmp::less(input[i + 1], input[i]) {
                t.common.errorf("Less sort mismatch at %d in %v", i, input)
            }
            if cmp::compare(input[i], input[i + 1]) > 0 {
                t.common.errorf("Compare sort mismatch at %d in %v", i, input)
            }
            i += 1
        }
    }
}

export function test_or(mutable t: &testing::T) {
    let cases: [struct { in: [integer], want: integer }] = [
        struct { in: [integer], want: integer } { in: nil, want: 0 },
        struct { in: [integer], want: integer } { in: [0], want: 0 },
        struct { in: [integer], want: integer } { in: [1], want: 1 },
        struct { in: [integer], want: integer } { in: [0, 2], want: 2 },
        struct { in: [integer], want: integer } { in: [3, 0], want: 3 },
        struct { in: [integer], want: integer } { in: [4, 5], want: 4 },
        struct { in: [integer], want: integer } { in: [0, 6, 7], want: 6 }
    ]
    for tc in cases {
        {
            let got = cmp::or_else(tc.in...)
            if got != tc.want {
                t.common.errorf("cmp.Or(%v) = %v; want %v", tc.in, got, tc.want)
            }
        }
    }
}

export function example_or() {
    let user_input1 = ""
    let user_input2 = "some text"
    fmt::println(cmp::or_else(user_input1, "default"))
    fmt::println(cmp::or_else(user_input2, "default"))
    fmt::println(cmp::or_else(user_input1, user_input2, "default"))
}

export function example_or_sort() {
    struct Order {
        export product: string,
        export customer: string,
        export price: float,
    }
    let orders: [Order] = [
        Order { product: "foo", customer: "alice", price: 1.00 },
        Order { product: "bar", customer: "bob", price: 3.00 },
        Order { product: "baz", customer: "carol", price: 4.00 },
        Order { product: "foo", customer: "alice", price: 2.00 },
        Order { product: "bar", customer: "carol", price: 1.00 },
        Order { product: "foo", customer: "bob", price: 4.00 }
    ]
    slices::sort_func(orders, function(a: Order, b: Order) -> integer {
        return cmp::or_else(strings::compare(a.customer, b.customer), strings::compare(a.product, b.product), cmp::compare(b.price, a.price))
    })
    for order in orders {
        fmt::printf("%s %s %.2f\n", order.product, order.customer, order.price)
    }
}

export function example_less() {
    fmt::println(cmp::less(1, 2))
    fmt::println(cmp::less("a", "aa"))
    fmt::println(cmp::less(1.0, math::nan()))
    fmt::println(cmp::less(math::nan(), 1.0))
}

export function example_compare() {
    fmt::println(cmp::compare(1, 2))
    fmt::println(cmp::compare("a", "aa"))
    fmt::println(cmp::compare(1.5, 1.5))
    fmt::println(cmp::compare(math::nan(), 1.0))
}
