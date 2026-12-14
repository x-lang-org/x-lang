// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8154: cmd/5g: ICE in walkexpr walk.c

// X 0.0.1 — test/fixedbugs/issue8154.x
module main

function main() {
    let c = Channel<integer>::new()
    _ = ([[() -> unit]; 1]) { [function() {
        c.receive()
    }] }
}
