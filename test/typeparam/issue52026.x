// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue52026.x
module main

function return_option<T>(n: integer) -> Option<T> {
    if n == 1 {
        return Some<T> {}
    } else {
        return None {}
    }
}

export interface Option<T> {
    private function sealed_option()
}

export struct Some<T> {
    val: T,
}

export function (s: Some<T>).value() -> T {
    return s.val
}

function (s: Some<T>).sealed_option() {
}

export struct None {}

function (s: None).sealed_option() {
}

function main() {
    let mutable s = return_option<integer>(1)
    _ = assert_as<Some<integer>>(s)
    s = return_option<integer>(0)
    _ = assert_as<None>(s)
    when s as any is {
        Some<integer> => {
            panic("s is a Some[int]")
        }
        None => {
        }
        _ => {
            panic("oops")
        }
    }
}
