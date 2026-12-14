// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/example_interface_test.go
module sort_test

import fmt
import sort

export struct Person {
    export name: string,
    export age: integer,
}

export function (p: Person).string() -> string {
    return fmt::sprintf("%s: %d", p.name, p.age)
}

// ByAge implements sort.Interface for []Person based on
// the Age field.
export type ByAge = [Person]

export function (a: ByAge).len() -> integer {
    return a.length()
}

export function (mutable a: ByAge).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: ByAge).less(i: integer, j: integer) -> boolean {
    return a[i].age < a[j].age
}

export function example() {
    let people: [Person] = [Person { name: "Bob", age: 31 }, Person { name: "John", age: 42 }, Person { name: "Michael", age: 17 }, Person { name: "Jenny", age: 26 }]
    fmt::println(people)
    sort::sort(people as ByAge)
    fmt::println(people)
    sort::slice(people, function(i: integer, j: integer) -> boolean {
        return people[i].age > people[j].age
    })
    fmt::println(people)
}
