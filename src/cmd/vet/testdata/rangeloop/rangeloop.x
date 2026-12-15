// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the rangeloop checker.

module rangeloop

export function range_loop_tests() {
    let mutable s: [integer] = nil
    for (i, v) in s {
        concurrently { function() {
                println(i)
                println(v)
            }() }
    }
}
