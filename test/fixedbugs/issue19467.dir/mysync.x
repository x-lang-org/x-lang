// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19467.dir/mysync.x
module mysync

import runtime

export struct WaitGroup {
    export callers: [uintptr],
}

export function (mutable wg: &WaitGroup).add(x: integer) {
    wg.callers = ([uintptr])::with_length(32)
    let n = runtime::callers(1, wg.callers)
    wg.callers = wg.callers[..<n]
}

export function (mutable wg: &WaitGroup).done() {
    wg.add(-1)
}
