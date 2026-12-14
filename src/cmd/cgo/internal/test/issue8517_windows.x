// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue8517_windows.go
module cgotest

import "C" as c
import syscall
import testing
import unsafe

let mutable issue8517counter: integer = 0

let mutable kernel32 = syscall::must_load_dll("kernel32.dll")

let mutable get_process_handle_count = kernel32.must_find_proc("GetProcessHandleCount")

function process_handle_count(mutable t: &testing::T) -> integer {
    const CURRENT_PROCESS = ~(0 as uintptr)
    let mutable c: uint32 = 0
    let (r, _, err) = get_process_handle_count.call(CURRENT_PROCESS, (&c) as unsafe::Pointer as uintptr)
    if r == 0 {
        t.common.fatal(err)
    }
    return c as integer
}

function test8517(mutable t: &testing::T) {
    let c1 = process_handle_count(t)
    c::test_handle_leaks()
    let c2 = process_handle_count(t)
    if c1 + issue8517counter <= c2 {
        t.common.fatalf("too many handles leaked: issue8517counter=%v c1=%v c2=%v", issue8517counter, c1, c2)
    }
}

//export testHandleLeaksCallback
function test_handle_leaks_callback() {
    issue8517counter += 1
}
