// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug324.dir/prog.x
module main

import "./p"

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
    let mutable px: p::Exported = any::zero()
    px = p::x
    defer function() {
        recover()
    }()
    x = assert_as<Exported>(px)
    println("should not get this far")
    x.private()
}
