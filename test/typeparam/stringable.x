// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/stringable.x
module main

import fmt
import strconv
import strings

export interface Stringer {
    function string() -> string
}

// StringableList is a slice of some type, where the type
// must have a String method.
export type StringableList<T: Stringer> = [T]

export function (s: StringableList<T>).string() -> string {
    let mutable sb = strings::Builder {}
    for (i, v) in s {
        if i > 0 {
            sb.write_string(", ")
        }
        sb.write_string(v.string())
    }
    return sb.string()
}

type Myint = integer

export function (a: Myint).string() -> string {
    return strconv::itoa(a as integer)
}

function main() {
    let v: StringableList<Myint> = [1 as Myint, 2 as Myint]
    {
        let got = v.string()
        let want = "1, 2"
        if got != want {
            panic(fmt::sprintf("got %s, want %s", got, want))
        }
    }
}
