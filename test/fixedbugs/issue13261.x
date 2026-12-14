// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Taking the address of a parenthesized composite literal is permitted.

// X 0.0.1 — test/fixedbugs/issue13261.x
module main

export struct T {}

function main() {
    _ = &T {}
    _ = &T {}
    _ = &T {}
    _ = &struct {}
    _ = &struct {}
    _ = &struct {}
    when &T {} is {
    }
    when &T {} is {
    }
    when &T {} is {
    }
    when &struct {} is {
    }
    when &struct {} is {
    }
    when &struct {} is {
    }
}
