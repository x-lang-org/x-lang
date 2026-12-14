// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6004.x
module main

function main() {
    _ = nil
    (_, _) = (nil, 1)
    (_, _) = (1, nil)
    _ = nil.appending_all([1, 2, 3])
}
