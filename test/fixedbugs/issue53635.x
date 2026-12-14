// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53635.x
module main

function main() {
    f<integer>()
}

function f<T>() {
    when nil as [T] is {
        nil => {
        }
        _ => {
            panic("FAIL")
        }
    }
    when nil as () -> T is {
        nil => {
        }
        _ => {
            panic("FAIL")
        }
    }
    when nil as {integer: T} is {
        nil => {
        }
        _ => {
            panic("FAIL")
        }
    }
}
