// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/closure7.x
module main

function g(f: () -> unit) {
}

// Must have exportable name
export function f() {
    g(function() {
        let ch = Channel<integer>::new()
        loop {
            wait race {
                ch.receive() => {
                    return
                }
                _ => {
                }
            }
        }
    })
}

function main() {
    f()
}
