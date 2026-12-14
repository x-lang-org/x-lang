// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 7346 : internal error "doasm" error due to checknil
// of a nil literal.

// X 0.0.1 — test/fixedbugs/issue7346.x
module main

function main() {
    _ = *(nil as &integer)
}
