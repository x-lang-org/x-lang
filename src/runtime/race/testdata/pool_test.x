// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import sync
import testing
import time

export function test_race_pool(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 10 {
            let mutable c = Channel<integer>::new()
            let mutable p = &sync::Pool { new: function() -> any {
                return ([byte])::with_length(10)
            } }
            let mutable x = assert_as<[byte]>(p.get())
            x[0] = 1
            p.put(x)
            concurrently { function() {
                    let mutable y = assert_as<[byte]>(p.get())
                    y[0] = 2
                    c.send(1)
                }() }
            x[0] = 3
            c.receive()
            i += 1
        }
    }
}

export function test_no_race_pool(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 10 {
            let mutable p = &sync::Pool { new: function() -> any {
                return ([byte])::with_length(10)
            } }
            let mutable x = assert_as<[byte]>(p.get())
            x[0] = 1
            p.put(x)
            concurrently { function() {
                    let mutable y = assert_as<[byte]>(p.get())
                    y[0] = 2
                    p.put(y)
                }() }
            time::sleep(100 * time::MILLISECOND)
            x = assert_as<[byte]>(p.get())
            x[0] = 3
            i += 1
        }
    }
}
