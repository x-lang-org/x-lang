// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49029.x
module p

struct S {
    f: () -> unit,
}

function f() {
    let ch = Channel<struct {}>::new(1)
    _ = ([struct { slice: [S] }; 5]) { struct { slice: [S] } {}, struct { slice: [S] } {}, struct { slice: [S] } {}, struct { slice: [S] } {}, struct { slice: [S] } { slice: [S { f: function() {
        ch.send(struct {})
    } }] } }
}
