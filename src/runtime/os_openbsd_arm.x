// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_openbsd_arm.go
module runtime

function checkgoarm() {
    if get_cpu_count() > 1 and goarm < 7 {
        print("runtime: this system has multiple CPUs and must use\n")
        print("atomic synchronization instructions. Recompile using GOARM=7.\n")
        exit(1)
    }
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}
