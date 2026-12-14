// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/gostringer_example_test.go
module fmt_test

import fmt

// Address has a City, State and a Country.
export struct Address {
    export city: string,
    export state: string,
    export country: string,
}

// Person has a Name, Age and Address.
export struct Person {
    export name: string,
    export age: uint,
    export addr: &Address,
}

// Person.go_string makes Person satisfy the GoStringer interface.
// The return value is valid Go code that can be used to reproduce the Person struct.
export function (p: Person).go_string() -> string {
    if p.addr != nil {
        return fmt::sprintf("Person{Name: %q, Age: %d, Addr: &Address{City: %q, State: %q, Country: %q}}", p.name, p.age as integer, p.addr.city, p.addr.state, p.addr.country)
    }
    return fmt::sprintf("Person{Name: %q, Age: %d}", p.name, p.age as integer)
}

export function example_go_stringer() {
    let p1 = Person { name: "Warren", age: 31, addr: &Address { city: "Denver", state: "CO", country: "U.S.A." } }
    fmt::printf("%#v\n", p1)
    let p2 = Person { name: "Theia", age: 4 }
    fmt::printf("%#v\n", p2)
}
