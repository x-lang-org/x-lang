// build
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue81165.x
module main

struct SomeType {}

alias SomeTypeAlias = &SomeType

//x:noinline
export function (tm: SomeTypeAlias).failed_link<T>(v: T) {
    println(v)
}

//x:noinline
export function (tm: &SomeType).success_link<T>(v: T) {
    println(v)
}

function main() {
    let mutable value = SomeType {}
    value.success_link(42)
    value.failed_link(42)
}
