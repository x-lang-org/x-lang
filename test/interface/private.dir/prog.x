// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that unexported methods are not visible outside the package.
// Does not compile.

// X 0.0.1 — test/interface/private.dir/prog.x
module main

export interface Exported {
    private function private()
}

export struct Implementation {}

function (p: &Implementation).private() {
}

function main() {
    let mutable x: Exported = nil
    x = &Implementation {}
    x.private()
    let mutable px: Exported = any::zero()
    px = p.x
    px.private()
    px = &Implementation {}
    x = px
}
