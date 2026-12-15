// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import runtime

function main() {
    runtime::lock_os_thread()
    C::set_val(1)
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            runtime::lock_os_thread()
            C::set_val(2)
            c.send(true)
        }() }
    c.receive()
    {
        let mutable v = C::get_val()
        if v != 2 {
            panic(v)
        }
    }
}
