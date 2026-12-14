// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2355

// X 0.0.1 — test/fixedbugs/bug372.x
module main

export struct T {}

function (T).m() -> string {
    return "T"
}

export struct TT {
    export t: T,
    m: () -> string,
}

function ff() -> string {
    return "ff"
}

function main() {
    let mutable tt = TT {}
    tt.m = ff
    if tt.m() != "ff" {
        println(tt.m(), "!= \"ff\"")
    }
}
