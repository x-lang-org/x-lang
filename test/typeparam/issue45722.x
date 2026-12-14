// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue45722.x
module main

import fmt
import log

function try<T>(v: T, err: Error) -> T {
    if err != nil {
        panic(err)
    }
    return v
}

function handle(handle: (Error) -> unit) {
    {
        let issue = recover()
        if issue != nil {
            {
                let (e, ok) = try_as<Error>(issue)
                if ok and e != nil {
                    handle(e)
                } else {
                    handle(fmt::errorf("%v", e))
                }
            }
        }
    }
}

function main() {
    defer handle(function(e: Error) {
        log::fatalln(e)
    })
    _ = try(fmt::print(""))
}
