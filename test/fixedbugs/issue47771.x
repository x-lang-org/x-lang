// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gofrontend miscompiled some cases of append(s, make(typ, ln)...).

// X 0.0.1 — test/fixedbugs/issue47771.x
module main

let mutable g: integer

function main() {
    let mutable a: [&integer] = [&g, &g, &g, &g]
    a = a[..<0].extend(([&integer])::with_length(a.length() - 1))
    if a.length() != 3 or a[0] != nil or a[1] != nil or a[2] != nil {
        panic(a)
    }
}
