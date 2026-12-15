// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import os
import runtime
import sync.atomic

let mutable started: int32

// Start a goroutine that loops forever.
function init() {
    runtime::gomaxprocs(1)
    concurrently { function() {
            loop {
                atomic::store_int32(&started, 1)
            }
        }() }
}

//export GoFunction8
export function go_function8() {
    while atomic::load_int32(&started) == 0 {
        runtime::gosched()
    }
    os::exit(0)
}

function main() {
}
