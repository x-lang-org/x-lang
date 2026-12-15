// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import time

//export go_callback
function go_callback() {
}

function main() {
    {
        let mutable i = 0
        while i < 2 {
            concurrently { function() {
                    loop {
                        C::foo()
                    }
                }() }
            i += 1
        }
    }
    time::sleep(1000 * time::MILLISECOND)
}
