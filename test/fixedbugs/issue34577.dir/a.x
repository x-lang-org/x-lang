// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue34577.dir/a.x
module a

export struct A {
    x: integer,
}

export interface AI {
    private function bar()
}

export type AC = integer

function (ab: AC).bar() {
}

export const ACC = 101 as AC

//x:noinline
export function w(a: A, k: any, v: any) -> A {
    return A { x: 3 }
}
