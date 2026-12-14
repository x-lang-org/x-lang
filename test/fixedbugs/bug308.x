// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1136

// X 0.0.1 — test/fixedbugs/bug308.x
module main

import fmt

function log1(f: string, argv: [any]...) {
    fmt::printf("log: %s\n", fmt::sprintf(f, argv...))
}

function main() {
    log1("%d", 42)
}
