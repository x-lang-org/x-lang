// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import reflect
import testing

export function test_race_reflect_rw(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable i = 0
    let mutable v = reflect::value_of(&i)
    concurrently { function() {
            v.elem().set(reflect::value_of(1))
            ch.send(true)
        }() }
    _ = v.elem().int()
    ch.receive()
}

export function test_race_reflect_ww(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable i = 0
    let mutable v = reflect::value_of(&i)
    concurrently { function() {
            v.elem().set(reflect::value_of(1))
            ch.send(true)
        }() }
    v.elem().set(reflect::value_of(2))
    ch.receive()
}

export function test_race_reflect_copy_ww(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([byte])::with_length(2)
    let mutable v = reflect::value_of(a)
    concurrently { function() {
            reflect::copy(v, v)
            ch.send(true)
        }() }
    reflect::copy(v, v)
    ch.receive()
}
