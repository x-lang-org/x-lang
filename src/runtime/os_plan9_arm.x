// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os_plan9_arm.x
module runtime

function checkgoarm() {
    return
}

//x:nosplit
function cputicks_inner() -> int64 {
    return nanotime_inner()
}
