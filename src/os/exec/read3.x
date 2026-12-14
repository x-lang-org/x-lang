// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// This is a test program that verifies that it can read from
// descriptor 3 and that no other descriptors are open.
// This is not done via TestHelperProcess and GO_EXEC_TEST_PID
// because we want to ensure that this program does not use cgo,
// because C libraries can open file descriptors behind our backs
// and confuse the test. See issue 25628.

// Translated from go1.27.5 src/os/exec/read3.go
module main

import fmt
import internal.poll
import io
import os
import os.exec
import os.exec.internal.fdtest
import runtime

function main() {
    let mutable fd3 = os::new_file(3, "fd3")
    defer fd3.close()
    let (bs, err) = io::read_all(fd3)
    if err != nil {
        fmt::printf("ReadAll from fd 3: %v\n", err)
        os::exit(1)
    }
    {
        let mutable fd = 4 as uintptr
        while fd <= 100 {
            if poll::is_poll_descriptor(fd) {
                fd += 1
                continue
            }
            if not fdtest::exists(fd) {
                fd += 1
                continue
            }
            fmt::printf("leaked parent file. fdtest.Exists(%d) got true want false\n", fd)
            let fdfile = fmt::sprintf("/proc/self/fd/%d", fd)
            let (link, mutable err) = os::readlink(fdfile)
            fmt::printf("readlink(%q) = %q, %v\n", fdfile, link, err)
            let mutable args: [string] = nil
            when runtime::GOOS is {
                "plan9" => {
                    args = [fmt::sprintf("/proc/%d/fd", os::getpid())]
                }
                "aix" | "solaris" | "illumos" => {
                    args = [fmt::sprint(os::getpid())]
                }
                _ => {
                    args = ["-p", fmt::sprint(os::getpid())]
                }
            }
            let mutable ofcmd = "lsof"
            when runtime::GOOS is {
                "dragonfly" | "freebsd" | "netbsd" | "openbsd" => {
                    ofcmd = "fstat"
                }
                "plan9" => {
                    ofcmd = "/bin/cat"
                }
                "aix" => {
                    ofcmd = "procfiles"
                }
                "solaris" | "illumos" => {
                    ofcmd = "pfiles"
                }
            }
            let cmd = exec::command(ofcmd, args...)
            let mutable out: any = any::zero()
            (out, err) = cmd.combined_output()
            if err != nil {
                fmt::fprintf(os::stderr, "%#q failed: %v\n", cmd, err)
            }
            fmt::printf("%s", out)
            os::exit(1)
            fd += 1
        }
    }
    os::stdout.write(bs)
}
