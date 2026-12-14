// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27232.x
module p

export alias F = (T) -> unit

export interface T {
    private function m(_: F)
}

struct T_inner {}

function (T_inner).m(_: F) {
}
