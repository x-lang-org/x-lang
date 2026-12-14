// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3937: unhelpful typechecking loop message
// for identifiers wrongly used as types.

// X 0.0.1 — test/fixedbugs/bug464.x
module main

function foo(x: Foo) {
}
