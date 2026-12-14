// compile -d=ssa/check/seed=1
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58161.x
module main

export function f<G: integer>() -> integer {
    return ([integer])::with_length((nil as [G]).copy_from(nil as [G])).length()
}

function main() {
    f<integer>()
}
