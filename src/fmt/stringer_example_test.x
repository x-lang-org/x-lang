// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/stringer_example_test.go
module fmt_test

import fmt

// Animal has a Name and an Age to represent an animal.
export struct Animal {
    export name: string,
    export age: uint,
}

// Animal.string makes Animal satisfy the Stringer interface.
export function (a: Animal).string() -> string {
    return fmt::sprintf("%v (%d)", a.name, a.age)
}

export function example_stringer() {
    let a = Animal { name: "Gopher", age: 2 }
    fmt::println(a)
}
