// errorcheck
// Copyright 2018 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 14988: declaring a map with an invalid key type should not cause a
//              fatal panic.

// X 0.0.1 — test/fixedbugs/issue28058.x
module main

let mutable x_inner: {() -> unit: integer}

export let mutable x: {() -> unit: integer}
