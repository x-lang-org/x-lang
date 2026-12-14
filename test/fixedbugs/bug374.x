// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1556

// X 0.0.1 — test/fixedbugs/bug374.x
module foo

export interface I {
    private function m() -> integer
}

export type T = integer

function (T).m(buf: [byte]) -> (integer, Xxxx) {
    return (0, nil)
}
