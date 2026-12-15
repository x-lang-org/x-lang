// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import os
import sync
import time

function main() {
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable f_1 = function() {
        defer wg.done()
        {
            let mutable i = 0
            while i < 100 {
                time::sleep(time::MICROSECOND)
                mu.lock()
                let mutable s = fmt::sprint(i)
                os::setenv("TSAN_TEST" + s, s)
                mu.unlock()
                i += 1
            }
        }
    }
    wg.add(2)
    concurrently { f_1() }
    concurrently { f_1() }
    wg.wait()
}
