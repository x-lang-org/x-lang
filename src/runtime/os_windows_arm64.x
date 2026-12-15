// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os_windows_arm64.x
module runtime

import unsafe

//x:nosplit
function cputicks_inner() -> int64 {
    let mutable counter: int64 = 0
    stdcall(query_performance_counter, (&counter) as unsafe::Pointer as uintptr)
    return counter
}

function stackcheck() {
}
