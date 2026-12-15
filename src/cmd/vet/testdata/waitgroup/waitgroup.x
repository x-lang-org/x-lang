// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the waitgroup checker.

module waitgroup

import sync

function _() {
    let mutable wg: &sync::WaitGroup = nil
    wg.add(1)
    concurrently { function() {
            wg.add(1)
            defer wg.done()
        }() }
    wg.wait()
}
