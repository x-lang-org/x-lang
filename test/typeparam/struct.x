// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/struct.x
module main

import fmt

export struct E<T> {
    v: T,
}

export struct S1 {
    export e: E<integer>,
    v: string,
}

export alias Eint = E<integer>

export alias Ebool = E<boolean>

export alias Eint2 = Eint

export struct S2 {
    export eint: Eint,
    export ebool: Ebool,
    v: string,
}

export struct S3 {
    export e: &E<integer>,
}

function main() {
    let s1 = S1 { e: Eint { v: 2 }, v: "foo" }
    {
        let got = s1.e.v
        let want = 2
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let s2 = S2 { eint: Eint { v: 3 }, ebool: Ebool { v: true }, v: "foo" }
    {
        let got = s2.eint.v
        let want = 3
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let mutable s3 = S3 {}
    s3.e = &Eint { v: 4 }
    {
        let got = s3.e.v
        let want = 4
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
