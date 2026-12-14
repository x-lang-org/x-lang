// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19467.dir/z.x
module main

import log
import runtime
import "./mysync"

function main() {
    let wg: mysync::WaitGroup = any::zero()
    wg.done()
    let mutable ci = runtime::callers_frames(wg.callers)
    let mutable frames = ([runtime::Frame])::with_capacity(4)
    loop {
        let (frame, more) = ci.next()
        frames = frames.appending(frame)
        if not more {
            break
        }
    }
    let expecting = ["test/mysync.(*WaitGroup).Add", "test/mysync.(*WaitGroup).Done"]
    {
        let mutable i = 0
        while i < 2 {
            if frames[i].function != expecting[i] {
                log::fatalf("frame %d: got %s, want %s", i, frames[i].function, expecting[i])
            }
            i += 1
        }
    }
}
