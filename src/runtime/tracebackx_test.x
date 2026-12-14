// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/tracebackx_test.go
module runtime

import unsafe as _

//go:linkname x_test_sp_write runtime.XTestSPWrite
export function x_test_sp_write(t: TestingT) {
    let done = Channel<boolean>::new()
    concurrently { function() {
        test_sp_write()
        done.send(true)
    }() }
    done.receive()
}
