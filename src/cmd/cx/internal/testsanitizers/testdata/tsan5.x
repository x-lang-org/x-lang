// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import os
import os.user
import runtime
import sync

function main() {
    let (mutable u, mutable err) = user::current()
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(0)
    }
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 20 {
            wg.add(2)
            concurrently { function() {
                    defer wg.done()
                    {
                        let mutable i_1 = 0
                        while i_1 < 1000 {
                            user::lookup(u.username)
                            runtime::gosched()
                            i_1 += 1
                        }
                    }
                }() }
            concurrently { function() {
                    defer wg.done()
                    {
                        let mutable i_2 = 0
                        while i_2 < 1000 {
                            let mutable p_1 = C::malloc(C::size_t(u.username.length() + 1))
                            runtime::gosched()
                            C::free(p_1)
                            i_2 += 1
                        }
                    }
                }() }
            i += 1
        }
    }
    wg.wait()
}
