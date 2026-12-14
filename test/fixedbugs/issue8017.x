// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issues 8017 and 8058: walk modifies nodes generated
// by slicelit and causes an internal error afterwards
// when gen_as_init parses it back.

// X 0.0.1 — test/fixedbugs/issue8017.x
module main

export function f() {
    let ch: Channel<integer> = nil
    wait race {
        ch.receive() => {
        }
        Channel<integer>::new(([[integer]; 2]) { (nil as [[integer]])[ch.length()], [] }.length()).receive() => {
        }
    }
}

export function g() {
    wait race {
        ([[Channel<integer>]; 1]) { [] }[0][0].receive() => {
        }
        _ => {
        }
    }
}
