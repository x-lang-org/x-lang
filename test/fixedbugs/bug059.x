// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug059.x
module main

import os

export function p(a: [string]) -> string {
    let mutable s = "{"
    {
        let mutable i = 0
        while i < 2 {
            if i > 0 {
                s += ","
            }
            s += "\"" + a[i] + "\""
            i += 1
        }
    }
    s += "}"
    return s
}

function main() {
    let mutable m = ({string: [string]})::new()
    let mutable as = &([string; 2])::zero()
    as[0] = "0"
    as[1] = "1"
    m["0"] = as[0..]
    let mutable a = m["0"]
    a[0] = "x"
    m["0"][0] = "deleted"
    if m["0"][0] != "deleted" {
        os::exit(1)
    }
}
