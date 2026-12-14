// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/runtime_linux_test.go
module runtime_test

import runtime as .
import syscall
import testing
import time
import unsafe

let mutable pid: integer

let mutable tid: integer

function init() {
    (pid, tid) = (syscall::getpid(), syscall::gettid())
    lock_os_thread()
    sys_nanosleep = function(d: time::Duration) {
        let mutable ts = syscall::nsec_to_timespec(d.nanoseconds())
        loop {
            {
                let err = syscall::nanosleep(&ts, &ts)
                if err != syscall::EINTR {
                    return
                }
            }
        }
    }
}

//go:linkname test_lock_os_thread runtime.TestLockOSThread
export function test_lock_os_thread(mutable t: &testing::T) {
    if pid != tid {
        t.fatalf("pid=%d but tid=%d", pid, tid)
    }
}

//go:linkname test_mincore_error_sign runtime.TestMincoreErrorSign
// Test that error values are negative.
// Use a misaligned pointer to get -EINVAL.
export function test_mincore_error_sign(mutable t: &testing::T) {
    let mutable dst: byte = 0
    let v = mincore(unsafe::add((&int32::zero()) as unsafe::Pointer, 1), 1, &dst)
    const EINVAL = 0x16
    if v != -EINVAL {
        t.errorf("mincore = %v, want %v", v, -EINVAL)
    }
}

//go:linkname test_parse_release runtime.TestParseRelease
export function test_parse_release(mutable t: &testing::T) {
    let tests: [struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean }] = [struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "6.1.0",
        major: 6,
        minor: 1,
        patch: 0,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "5.15.0-91-generic",
        major: 5,
        minor: 15,
        patch: 0,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "4.19.0+",
        major: 4,
        minor: 19,
        patch: 0,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "6.6.0-rc1",
        major: 6,
        minor: 6,
        patch: 0,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "3.4.35_hi3535",
        major: 3,
        minor: 4,
        patch: 35,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "2.6.32_synology",
        major: 2,
        minor: 6,
        patch: 32,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "3.10",
        major: 3,
        minor: 10,
        patch: 0,
        ok: true,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "3",
        major: 0,
        minor: 0,
        patch: 0,
        ok: false,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "3-rc1",
        major: 0,
        minor: 0,
        patch: 0,
        ok: false,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "",
        major: 0,
        minor: 0,
        patch: 0,
        ok: false,
    }, struct { in: string, major: integer, minor: integer, patch: integer, ok: boolean } {
        in: "bogus",
        major: 0,
        minor: 0,
        patch: 0,
        ok: false,
    }]
    for tt in tests {
        let (major, minor, patch, ok) = parse_release(tt.in)
        if major != tt.major or minor != tt.minor or patch != tt.patch or ok != tt.ok {
            t.errorf("ParseRelease(%q) = (%d, %d, %d, %v); want (%d, %d, %d, %v)", tt.in, major, minor, patch, ok, tt.major, tt.minor, tt.patch, tt.ok)
        }
    }
}

//go:linkname test_kernel_struct_size runtime.TestKernelStructSize
export function test_kernel_struct_size(mutable t: &testing::T) {
    {
        let have = unsafe::sizeof(Siginfo {})
        let want = siginfo_max_size as uintptr
        if have != want {
            t.errorf("Go's siginfo struct is %d bytes long; kernel expects %d", have, want)
        }
    }
    {
        let have = unsafe::sizeof(Sigevent {})
        let want = sigevent_max_size as uintptr
        if have != want {
            t.errorf("Go's sigevent struct is %d bytes long; kernel expects %d", have, want)
        }
    }
}
