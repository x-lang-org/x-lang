// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61264: IncDec statements involving composite literals caused in ICE in gccgo.

// X 0.0.1 — test/fixedbugs/gcc61264.x
module main

function main() {
    ({integer: integer})::new()[0] += 1
}
