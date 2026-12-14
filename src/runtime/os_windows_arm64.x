// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_windows_arm64.go
module runtime

import unsafe

//go:nosplit
function cputicks() -> int64 {
    let mutable counter: int64 = 0
    stdcall(query_performance_counter, (&counter) as unsafe::Pointer as uintptr)
    return counter
}

function stackcheck() {
}
