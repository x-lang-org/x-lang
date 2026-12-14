// build
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue64826.x
module main

function main() {
    f(g(false))
}

function g(b: boolean) -> string {
    if b {
        return "z"
    }
    return "q"
}

function f(x: string) -> integer {
    when x.length() is {
        4 => {
            return 4
        }
        5 => {
            return 5
        }
        6 => {
            return 6
        }
        7 => {
            return 7
        }
        8 => {
            return 8
        }
        9 => {
            return 9
        }
        10 => {
            return 10
        }
        11 => {
            return 11
        }
    }
    return 0
}
