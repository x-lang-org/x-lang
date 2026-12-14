// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Internal compiler crash used to stop errors during second copy.

// X 0.0.1 — test/fixedbugs/issue7310.x
module main

function main() {
    _ = nil.copy_from(nil as [integer])
    _ = (nil as [integer]).copy_from(nil)
    _ = 1 + true
}
