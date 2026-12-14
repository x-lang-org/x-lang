// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue67255.x
module main

let mutable zero: integer

let mutable sink: any

function main() {
    let mutable objs: [[&byte]] = nil
    {
        let mutable i = 10
        while i < 200 {
            objs = objs.appending(([&byte])::with_length(i))
            i += 1
        }
    }
    sink = objs
    for _ in 0..<10000 {
        sink = ([&byte])::with_length(1024)
        for s in objs {
            s = s.extend(([&byte])::with_length(zero))
        }
    }
}
