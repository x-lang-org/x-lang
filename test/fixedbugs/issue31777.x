// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Compile with static map literal.

// X 0.0.1 — test/fixedbugs/issue31777.x
module p

interface I {
    private function j()
}

struct S {}

function (S).j() {
}

type Foo = {string: I}

let f = { "1": S {}, "2": S {} }
