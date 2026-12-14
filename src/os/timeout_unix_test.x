// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !plan9 && !wasip1 && !windows

// Translated from go1.27.5 src/os/timeout_unix_test.go
module os_test

import os
import os.signal
import syscall
import testing
import time
import unsafe as _

function init() {
    pipe_deadlines_test_cases = [PipeDeadlineTest { name: "anonymous pipe", create: function(mutable t: &testing::T) -> (&os::File, &os::File) {
        let mutable r: &os::File = nil
        let mutable w: &os::File = nil
        let mutable err: Error = nil
        (r, w, err) = os::pipe()
        if err != nil {
            t.fatal(err)
        }
        return (r, w)
    } }]
}

//go:linkname test_tty_close os.TestTTYClose
// Closing a TTY while reading from it should not hang.  Issue 23943.
export function test_tty_close(mutable t: &testing::T) {
    signal::ignore(syscall::SIGTTIN)
    defer signal::reset(syscall::SIGTTIN)
    let (mutable f, err) = os::open("/dev/tty")
    if err != nil {
        t.skipf("skipping because opening /dev/tty failed: %v", err)
    }
    concurrently { function() {
        let buf: [byte; 1] = ([byte; 1])::zero()
        f.read(buf[..])
    }() }
    time::sleep(time::MILLISECOND)
    let c = Channel<boolean>::new()
    concurrently { function() {
        defer c.close()
        f.close()
    }() }
    wait race {
        c.receive() => {
        }
        time::after(time::SECOND).receive() => {
            t.error("timed out waiting for close")
        }
    }
}
