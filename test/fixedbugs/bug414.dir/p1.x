// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug414.dir/p1.x
module p1

import fmt

export interface Fer {
    private function f() -> string
}

export struct Object {}

function (this: &Object).f() -> string {
    return "Object.f"
}

export function print_fer(fer: Fer) {
    fmt::sprintln(fer.f())
}
