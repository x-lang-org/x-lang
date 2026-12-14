// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that we can defer the predeclared functions print and println.

// X 0.0.1 — test/deferprint.x
module main

function main() {
    defer println(42, true, false, true, 1.5, "world", nil as Channel<integer>, nil as [integer], nil as {string: integer}, nil as () -> unit, 255 as byte)
    defer println(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20)
    defer print("printing: ")
}
