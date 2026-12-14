// errorcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78314.x
module main

export function f() {
    for _ in nil as ((integer, [string]) -> boolean) -> unit {
    }
}

function main() {
}
