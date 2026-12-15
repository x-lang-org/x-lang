// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import runtime
import time

function main() {
    runtime::set_cx_traceback(0, C::msan_go_traceback, nil, nil)
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            defer function() {
                c.send(true)
            }()
            C::msan_go_loop()
        }() }
    while C::msan_go_ready() == 0 {
        time::sleep(time::MICROSECOND)
    }
    label 'loop_:
    loop {
        wait race {
            c.receive() => {
                break 'loop_
            }
            _ => {
                C::msan_go_send_signal()
                time::sleep(time::MICROSECOND)
            }
        }
    }
}
