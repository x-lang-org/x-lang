// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61258: gccgo crashed when deleting a zero-sized key from a map.

// X 0.0.1 — test/fixedbugs/gcc61258.x
module main

function main() {
    ({[boolean; 0]: integer})::new().remove(([boolean; 0])::zero())
}
