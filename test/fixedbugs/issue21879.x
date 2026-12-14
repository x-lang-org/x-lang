// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21879.x
module main

import runtime

function main() {
    println(caller().frame.function)
    println(caller().name())
}

function caller() -> Call {
    let pcs: [uintptr; 3] = ([uintptr; 3])::zero()
    let n = runtime::callers(1, pcs[..])
    let mutable frames = runtime::callers_frames(pcs[..<n])
    let (mutable frame, _) = frames.next()
    (frame, _) = frames.next()
    return Call { frame: frame }
}

struct Call {
    frame: runtime::Frame,
}

function (c: Call).name() -> string {
    return c.frame.function
}
