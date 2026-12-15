// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import runtime

//export GoRun
export function go_run() {
    runtime::lock_os_thread()
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            runtime::lock_os_thread()
            C::set_val(2)
            c.send(true)
        }() }
    c.receive()
}

function main() {
    {
        let mutable v = C::run()
        if v != 2 {
            panic(v)
        }
    }
}
