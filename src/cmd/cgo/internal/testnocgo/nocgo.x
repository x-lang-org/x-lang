// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that -static works when not using cgo.  This test is in
// misc/cgo to take advantage of the testing framework support for
// when -static is expected to work.

// Translated from go1.27.5 src/cmd/cgo/internal/testnocgo/nocgo.go
module nocgo

export function no_cgo() -> integer {
    let c = Channel<integer>::new()
    concurrently { function() {
        c.send(42)
    }() }
    return c.receive()
}
