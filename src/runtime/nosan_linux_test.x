// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The file contains tests that cannot run under race detector (or asan or msan) for some reason.
//
//go:build !race && !asan && !msan

// Translated from go1.27.5 src/runtime/nosan_linux_test.go
module runtime_test

import internal.abi
import runtime
import testing
import time
import unsafe

//go:linkname new_os_proc_done runtime.newOSProcDone
let mutable new_os_proc_done: boolean

//go:linkname new_os_proc_created runtime.newOSProcCreated
//go:nosplit
function new_os_proc_created() {
    new_os_proc_done = true
}

//go:linkname test_new_os_proc0 runtime.TestNewOSProc0
// Can't be run with -race, -asan, or -msan because it inserts calls into newOSProcCreated()
// that require a valid G/M.
export function test_new_os_proc0(mutable t: &testing::T) {
    runtime::new_os_proc0(0x800000, abi::func_pcabi_internal(new_os_proc_created) as unsafe::Pointer)
    let mutable check = time::new_ticker(100 * time::MILLISECOND)
    defer check.stop()
    let end = time::after(5 * time::SECOND)
    loop {
        wait race {
            check.c.receive() => {
                if new_os_proc_done {
                    return
                }
            }
            end.receive() => {
                t.fatalf("couldn't create new OS process")
            }
        }
    }
}
