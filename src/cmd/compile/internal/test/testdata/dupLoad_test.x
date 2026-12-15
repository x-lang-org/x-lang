// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This test makes sure that we don't split a single
// load up into two separate loads.

module main

import testing

//x:noinline
function read1(mutable b_1: [byte]) -> (uint16, uint16) {
    let mutable v = b_1[0]
    return ((v as uint16), (v as uint16) | ((b_1[1] as uint16) << 8))
}

function main1(mutable t: &testing::T) {
    const N = 100000
    let mutable done = Channel<boolean>::new(2)
    let mutable b_1 = ([byte])::with_length(2)
    concurrently { function() {
            {
                let mutable i = 0
                while i < N {
                    b_1[0] = (i as byte)
                    b_1[1] = (i as byte)
                    i += 1
                }
            }
            done.send(true)
        }() }
    concurrently { function() {
            {
                let mutable i_1 = 0
                while i_1 < N {
                    let (mutable x, mutable y) = read1(b_1)
                    if (x as byte) != (y as byte) {
                        t.errorf("x=%x y=%x\n", x, y)
                        done.send(false)
                        return
                    }
                    i_1 += 1
                }
            }
            done.send(true)
        }() }
    done.receive()
    done.receive()
}

//x:noinline
function read2(mutable b_1: [byte]) -> (uint16, uint16) {
    let mutable v = (b_1[1] as uint16) << 8
    return (v, (b_1[0] as uint16) | v)
}

function main2(mutable t: &testing::T) {
    const N = 100000
    let mutable done = Channel<boolean>::new(2)
    let mutable b_1 = ([byte])::with_length(2)
    concurrently { function() {
            {
                let mutable i = 0
                while i < N {
                    b_1[0] = (i as byte)
                    b_1[1] = (i as byte)
                    i += 1
                }
            }
            done.send(true)
        }() }
    concurrently { function() {
            {
                let mutable i_1 = 0
                while i_1 < N {
                    let (mutable x, mutable y) = read2(b_1)
                    if (x & 0xff00) != (y & 0xff00) {
                        t.errorf("x=%x y=%x\n", x, y)
                        done.send(false)
                        return
                    }
                    i_1 += 1
                }
            }
            done.send(true)
        }() }
    done.receive()
    done.receive()
}

export function test_dup_load(mutable t: &testing::T) {
    main1(t)
    main2(t)
}
