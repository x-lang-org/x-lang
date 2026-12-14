// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug462.x
module main

export struct T {
    export file: integer,
}

function main() {
    _ = T { : 1 }
}
