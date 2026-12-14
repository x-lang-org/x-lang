// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug324.dir/p.x
module p

export interface Exported {
    private function private()
}

export struct Implementation {}

function (p: &Implementation).private() {
    println("p.Implementation.private()")
}

export let x = &Implementation {}
