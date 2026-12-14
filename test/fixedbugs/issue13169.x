// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue13169.x
module main

export struct T {
    a: integer,
    b: integer,
    c: integer,
}

function usestack() {
    usestack1(32)
}

function usestack1(d: integer) -> byte {
    if d == 0 {
        return 0
    }
    let b: [byte; 1024] = ([byte; 1024])::zero()
    usestack1(d - 1)
    return b[3]
}

const N = 100000

function main() {
    let c = Channel<any>::new()
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < N {
                        c.send(&T {})
                        j += 1
                    }
                }
                done.send(true)
            }() }
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < N {
                        _ = assert_as<&T>(c.receive())
                        usestack()
                        j += 1
                    }
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 20 {
            done.receive()
            i += 1
        }
    }
}
