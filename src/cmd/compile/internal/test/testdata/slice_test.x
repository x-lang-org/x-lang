// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This test makes sure that t.s = t.s[0:x] doesn't write
// either the slice pointer or the capacity.
// See issue #14855.

module main

import testing

export const N = 1000000

export struct X {
    s: [integer],
}

export function test_slice(mutable t: &testing::T) {
    let mutable done = Channel<struct {}>::new()
    let mutable a_1 = ([integer])::with_length(N + 10)
    let mutable x = &X { s: a_1 }
    concurrently { function() {
            {
                let mutable i = 0
                while i < N {
                    x.s = x.s[1..<9]
                    i += 1
                }
            }
            done.send(struct {} {})
        }() }
    concurrently { function() {
            {
                let mutable i_1 = 0
                while i_1 < N {
                    x.s = x.s[0..<8]
                    i_1 += 1
                }
            }
            done.send(struct {} {})
        }() }
    done.receive()
    done.receive()
    if x.s.capacity() != (a_1.capacity() - N) {
        t.errorf("wanted cap=%d, got %d\n", a_1.capacity() - N, x.s.capacity())
    }
    if &x.s[0] != &a_1[N] {
        t.errorf("wanted ptr=%p, got %p\n", &a_1[N], &x.s[0])
    }
}
