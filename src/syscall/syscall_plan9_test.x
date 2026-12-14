// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_plan9_test.go
module syscall_test

import syscall
import testing
import unsafe as _

// testalias checks for aliasing of error strings returned by sys1 and sys2,
// which both call the function named fn in package syscall
function testalias(mutable t: &testing::T, fn: string, sys1: () -> Error, sys2: () -> Error) {
    let err = sys1().error()
    let errcopy = err as [byte] as string
    sys2()
    if err != errcopy {
        t.errorf("syscall.%s error string changed from %q to %q\n", fn, errcopy, err)
    }
}

//go:linkname test_plan9_syserr syscall.TestPlan9Syserr
export function test_plan9_syserr(t: &testing::T) {
    testalias(t, "Syscall", function() -> Error {
        return syscall::mkdir("/", 0)
    }, function() -> Error {
        return syscall::mkdir("#", 0)
    })
    testalias(t, "Syscall6", function() -> Error {
        return syscall::mount(0, 0, "", 0, "")
    }, function() -> Error {
        return syscall::mount(-1, 0, "", 0, "")
    })
    testalias(t, "seek", function() -> Error {
        let (_, err) = syscall::seek(0, 0, -1)
        return err
    }, function() -> Error {
        let (_, err) = syscall::seek(-1, 0, 0)
        return err
    })
}
