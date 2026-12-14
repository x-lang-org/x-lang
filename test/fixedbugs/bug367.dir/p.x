// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug367.dir/p.x
module p

export struct T {
    x: integer,
}

export struct S {}

function (p: &S).get() {
}

export interface I {
    private function get()
}

export function f(i: I) {
    i.get()
}
