// run
//x:build js
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test race condition between timers and wasm calls that led to memory corruption.

// X 0.0.1 — test/fixedbugs/issue38093.x
module main

import os
import syscall.js
import time

function main() {
    let ch1 = Channel<struct {}>::new()
    concurrently { function() {
        loop {
            time::sleep(5 * time::MILLISECOND)
            ch1.send(struct {})
        }
    }() }
    concurrently { function() {
        loop {
            time::sleep(8 * time::MILLISECOND)
            ch1.send(struct {})
        }
    }() }
    concurrently { function() {
        time::sleep(2 * time::SECOND)
        os::exit(0)
    }() }
    for _ in ch1 {
        let ch2 = Channel<struct {}>::new(1)
        let f = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
            ch2.send(struct {})
            return nil
        })
        defer f.release()
        let fn = js::global().get("Function").new("cb", "cb();")
        fn.invoke(f)
        ch2.receive()
    }
}
