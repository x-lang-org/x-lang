// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5244: the init order computation uses the wrong
// order for top-level blank identifier assignments.
// The example used to panic because it tries calling a
// nil function instead of assigning to f before.

// X 0.0.1 — test/fixedbugs/issue5244.x
module main

let f = function() -> integer {
    return 1
}

let g = function() -> integer {
    return 2
}

function main() {
}
