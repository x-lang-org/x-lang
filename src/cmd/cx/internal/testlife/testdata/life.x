// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cxlife

import "C" as c
import unsafe

export function run(mutable gen: integer, mutable x: integer, mutable y: integer, mutable a: [int32]) {
    let mutable n = ([int32])::with_length(x * y)
    {
        let mutable i = 0
        while i < gen {
            C::step(C::int(x), C::int(y), (((&a[0]) as unsafe::Pointer) as (&C::Int)), (((&n[0]) as unsafe::Pointer) as (&C::Int)))
            a.copy_from(n)
            i += 1
        }
    }
}

// Keep the channels visible from Go.
let mutable chans: [Channel<boolean>; 4]

// Double return value is just for testing.
//
//export GoStart
export function go_start(mutable i: C::Int, mutable xdim: C::Int, mutable ydim: C::Int, mutable xstart: C::Int, mutable xend: C::Int, mutable ystart: C::Int, mutable yend: C::Int, mutable a: &C::Int, mutable n: &C::Int) -> (integer, integer) {
    let mutable c = Channel<boolean>::new((C::MYCONST as integer))
    concurrently { function() {
            C::do_step(xdim, ydim, xstart, xend, ystart, yend, a, n)
            c.send(true)
        }() }
    chans[i] = c
    return ((i as integer), ((i + 100) as integer))
}

//export GoWait
export function go_wait(mutable i: C::Int) {
    chans[i].receive()
    chans[i] = nil
}
