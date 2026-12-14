// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test various parsing cases that are a little
// different now that send is a statement, not an expression.

// X 0.0.1 — test/chan/sendstmt.x
module main

function main() {
    chanchan()
    sendprec()
}

function chanchan() {
    let cc = Channel<Channel<integer>>::new(1)
    let c = Channel<integer>::new(1)
    cc.send(c)
    wait race {
        cc.receive().send(2) => {
        }
        _ => {
            panic("nonblock")
        }
    }
    if c.receive() != 2 {
        panic("bad receive")
    }
}

function sendprec() {
    let c = Channel<boolean>::new(1)
    c.send(false or true)
    if not (c.receive()) {
        panic("sent false")
    }
}
