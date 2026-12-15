// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import os
import os.signal
import sync.atomic
import syscall

let mutable sigio_count_1: int32

// Catch SIGIO.
//
//export GoCatchSIGIO
export function go_catch_sigio() {
    let mutable c = Channel<os::Signal>::new(1)
    signal::notify(c, syscall::SIGIO)
    concurrently { function() {
            for _ in c {
                atomic::add_int32(&sigio_count_1, 1)
            }
        }() }
}

// Raise SIGIO.
//
//export GoRaiseSIGIO
export function go_raise_sigio(mutable p: &C::Pthread_t) {
    C::c_raise_sigio(p)
}

// Return the number of SIGIO signals seen.
//
//export SIGIOCount
export function sigio_count() -> C::Int {
    return C::int(atomic::load_int32(&sigio_count_1))
}

function main() {
}
