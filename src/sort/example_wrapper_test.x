// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/example_wrapper_test.go
module sort_test

import fmt
import sort

export type Grams = integer

export function (g: Grams).string() -> string {
    return fmt::sprintf("%dg", g as integer)
}

export struct Organ {
    export name: string,
    export weight: Grams,
}

export type Organs = [&Organ]

export function (s: Organs).len() -> integer {
    return s.length()
}

export function (mutable s: Organs).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

// ByName implements sort.Interface by providing Less and using the Len and
// Swap methods of the embedded Organs value.
export struct ByName {
    export organs: Organs,
}

export function (self_recv: ByName).len() -> integer {
    return self_recv.organs.len()
}

export function (self_recv: ByName).swap(i: integer, j: integer) {
    self_recv.organs.swap(i, j)
}

export function (s: ByName).less(i: integer, j: integer) -> boolean {
    return s.organs[i].name < s.organs[j].name
}

// ByWeight implements sort.Interface by providing Less and using the Len and
// Swap methods of the embedded Organs value.
export struct ByWeight {
    export organs: Organs,
}

export function (self_recv: ByWeight).len() -> integer {
    return self_recv.organs.len()
}

export function (self_recv: ByWeight).swap(i: integer, j: integer) {
    self_recv.organs.swap(i, j)
}

export function (s: ByWeight).less(i: integer, j: integer) -> boolean {
    return s.organs[i].weight < s.organs[j].weight
}

export function example_sort_wrapper() {
    let s: [&Organ] = [
        &Organ { name: "brain", weight: 1340 }, &Organ { name: "heart", weight: 290 },
        &Organ { name: "liver", weight: 1494 }, &Organ { name: "pancreas", weight: 131 },
        &Organ { name: "prostate", weight: 62 }, &Organ { name: "spleen", weight: 162 }
    ]
    sort::sort(ByWeight { organs: s })
    fmt::println("Organs by weight:")
    print_organs(s)
    sort::sort(ByName { organs: s })
    fmt::println("Organs by name:")
    print_organs(s)
}

function print_organs(s: [&Organ]) {
    for o in s {
        fmt::printf("%-8s (%v)\n", o.name, o.weight)
    }
}
