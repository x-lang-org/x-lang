// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

function main() {
    const N = 10000
    let mutable done = Channel<boolean>::new(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                    C::func1()
                    done.send(true)
                }() }
            concurrently { function() {
                    C::func2(0)
                    done.send(true)
                }() }
            i += 1
        }
    }
    {
        let mutable i_1 = 0
        while i_1 < (2 * N) {
            done.receive()
            i_1 += 1
        }
    }
}
