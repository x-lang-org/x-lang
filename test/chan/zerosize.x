// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test making channels of a zero-sized type.

// X 0.0.1 — test/chan/zerosize.x
module main

function main() {
    _ = Channel<[byte; 0]>::new()
    _ = Channel<[byte; 0]>::new(1)
    _ = Channel<struct {}>::new()
    _ = Channel<struct {}>::new(1)
}
