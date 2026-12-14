// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Unified frontend generated unnecessary temporaries for expressions
// within unsafe.Sizeof, etc functions.

// X 0.0.1 — test/fixedbugs/issue62515.x
module main

import unsafe

export function f<G: integer>(g: G) -> (uintptr, uintptr, uintptr) {
    let c: Channel<() -> integer> = nil
    struct S {
        g: G,
        x: [integer],
    }
    return (unsafe::sizeof(S { g: g, x: ([integer])::with_length((c.receive())()) }), unsafe::alignof(S { g: g, x: ([integer])::with_length((c.receive())()) }), unsafe::offsetof(S { g: g, x: ([integer])::with_length((c.receive())()) }.x))
}

function main() {
    f(0)
}
