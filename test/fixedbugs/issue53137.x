// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53137.x
module main

import unsafe

export struct Embedded {
    export b: integer,
}

export struct S<K> {
    export a: K,
    export embedded: Embedded,
}

function show_offsets<K>(d: &S<K>) {
    let o1 = unsafe::offsetof(d.embedded.b)
    let o2 = unsafe::offsetof(d.embedded)
    if o1 != o2 {
        panic("offset mismatch")
    }
}

function main() {
    show_offsets(&S<integer> {})
}
