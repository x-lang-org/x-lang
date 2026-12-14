// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// selector expression resolves incorrectly for defined
// pointer types.

// X 0.0.1 — test/fixedbugs/issue21934.x
module main

export struct E {
    f: integer,
}

export struct T {
    export e: E,
}

function (&T).f() -> integer {
    return 0
}

export type P = &T

export type PP = &&T

function main() {
    let x: P = nil
    _ = x.f
    let y: PP = nil
    _ = y.f
}
