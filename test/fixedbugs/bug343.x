// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1900

// X 0.0.1 — test/fixedbugs/bug343.x
module main

function get_args(data: {string: any}, keys: [string]...) -> {string: string} {
    let mutable ret = ({string: string})::new()
    let mutable ok: boolean = false
    for k in keys {
        (ret[k], ok) = try_as<string>(data[k])
        if not ok {
        }
    }
    return ret
}

function main() {
    let x = get_args({ "x": "y" }, "x")
    if x["x"] != "y" {
        println("BUG bug343", x)
    }
}
