// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30566a.x
module main

import fmt

//x:noinline
function ident(s: string) -> string {
    return s
}

function return_second(x: boolean, s: string) -> string {
    return s
}

function ident_wrapper(s: string) -> string {
    return ident(s)
}

function main() {
    let got = return_second(false or ident_wrapper("bad") != "", ident("good"))
    if got != "good" {
        panic(fmt::sprintf("wanted \"good\", got \"%s\"", got))
    }
}
