// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/os_openbsd_arm.x
module runtime

function checkgoarm() {
    if get_cpu_count() > 1 and goarm < 7 {
        print("runtime: this system has multiple CPUs and must use\n")
        print("atomic synchronization instructions. Recompile using GOARM=7.\n")
        exit(1)
    }
}

//x:nosplit
function cputicks_inner() -> int64 {
    return nanotime_inner()
}
