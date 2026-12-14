// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && cgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue1435.go
module cgotest

import fmt
import internal.testenv
import os
import runtime
import sort
import strings
import syscall
import testing
import "C" as c

// compare_status is used to confirm the contents of the thread
// specific status files match expectations.
function compare_status(filter: string, expect: string) -> Error {
    let expected = filter + expect
    let pid = syscall::getpid()
    let (fs, err) = os::read_dir(fmt::sprintf("/proc/%d/task", pid))
    if err != nil {
        return fmt::errorf("unable to find %d tasks: %v", pid, err)
    }
    let expected_proc = fmt::sprintf("Pid:\t%d", pid)
    let mutable found_a_thread = false
    for f in fs {
        let tf = fmt::sprintf("/proc/%s/status", f.name())
        let (d, err) = os::read_file(tf)
        if err != nil {
            continue
        }
        let lines = strings::split(d as string, "\n")
        for line in lines {
            line = strings::trim_space(line)
            if strings::has_prefix(line, "Pid:\t") {
                if line != expected_proc {
                    break
                }
            }
            if strings::has_prefix(line, filter) {
                if line == expected {
                    found_a_thread = true
                    break
                }
                if filter == "Groups:" and strings::has_prefix(line, "Groups:\t") {
                    let a = strings::split(line[8..], " ")
                    sort::strings(a)
                    let got = strings::join(a, " ")
                    if got == expected[8..] {
                        found_a_thread = true
                        break
                    }
                }
                return fmt::errorf("%q got:%q want:%q (bad) [pid=%d file:'%s' %v]\n", tf, line, expected, pid, d as string, expected_proc)
            }
        }
    }
    if not found_a_thread {
        return fmt::errorf("found no thread /proc/<TID>/status files for process %q", expected_proc)
    }
    return nil
}

// test1435 test 9 glibc implemented setuid/gid syscall functions are
// mapped.  This test is a slightly more expansive test than that of
// src/syscall/syscall_linux_test.go:TestSetuidEtc() insofar as it
// launches concurrent threads from C code via CGo and validates that
// they are subject to the system calls being tested. For the actual
// Go functionality being tested here, the syscall_linux_test version
// is considered authoritative, but non-trivial improvements to that
// should be mirrored here.
function test1435(mutable t: &testing::T) {
    if syscall::getuid() != 0 {
        t.common.skip("skipping root only test")
    }
    if testing::short() and testenv::builder() != "" and os::getenv("USER") == "swarming" {
        t.common.skip("skipping root only test on a non-root builder")
    }
    if runtime::GOOS == "linux" {
        {
            let (_, err) = os::stat("/etc/alpine-release")
            if err == nil {
                t.common.skip("skipping failing test on alpine - go.dev/issue/19938")
            }
        }
    }
    // Launch some threads in C.
    const CTS = 5
    c::trial(CTS)
    defer c::cleanup()
    let vs: [struct { call: string, fn: () -> Error, filter: string, expect: string }] = [struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setegid(1)",
        fn: function() -> Error {
            return syscall::setegid(1)
        },
        filter: "Gid:",
        expect: "\t0\t1\t0\t1",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setegid(0)",
        fn: function() -> Error {
            return syscall::setegid(0)
        },
        filter: "Gid:",
        expect: "\t0\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Seteuid(1)",
        fn: function() -> Error {
            return syscall::seteuid(1)
        },
        filter: "Uid:",
        expect: "\t0\t1\t0\t1",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setuid(0)",
        fn: function() -> Error {
            return syscall::setuid(0)
        },
        filter: "Uid:",
        expect: "\t0\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setgid(1)",
        fn: function() -> Error {
            return syscall::setgid(1)
        },
        filter: "Gid:",
        expect: "\t1\t1\t1\t1",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setgid(0)",
        fn: function() -> Error {
            return syscall::setgid(0)
        },
        filter: "Gid:",
        expect: "\t0\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setgroups([]int{0,1,2,3})",
        fn: function() -> Error {
            return syscall::setgroups([0, 1, 2, 3])
        },
        filter: "Groups:",
        expect: "\t0 1 2 3",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setgroups(nil)",
        fn: function() -> Error {
            return syscall::setgroups(nil)
        },
        filter: "Groups:",
        expect: "",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setgroups([]int{0})",
        fn: function() -> Error {
            return syscall::setgroups([0])
        },
        filter: "Groups:",
        expect: "\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setregid(101,0)",
        fn: function() -> Error {
            return syscall::setregid(101, 0)
        },
        filter: "Gid:",
        expect: "\t101\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setregid(0,102)",
        fn: function() -> Error {
            return syscall::setregid(0, 102)
        },
        filter: "Gid:",
        expect: "\t0\t102\t102\t102",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setregid(0,0)",
        fn: function() -> Error {
            return syscall::setregid(0, 0)
        },
        filter: "Gid:",
        expect: "\t0\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setreuid(1,0)",
        fn: function() -> Error {
            return syscall::setreuid(1, 0)
        },
        filter: "Uid:",
        expect: "\t1\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setreuid(0,2)",
        fn: function() -> Error {
            return syscall::setreuid(0, 2)
        },
        filter: "Uid:",
        expect: "\t0\t2\t2\t2",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setreuid(0,0)",
        fn: function() -> Error {
            return syscall::setreuid(0, 0)
        },
        filter: "Uid:",
        expect: "\t0\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setresgid(101,0,102)",
        fn: function() -> Error {
            return syscall::setresgid(101, 0, 102)
        },
        filter: "Gid:",
        expect: "\t101\t0\t102\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setresgid(0,102,101)",
        fn: function() -> Error {
            return syscall::setresgid(0, 102, 101)
        },
        filter: "Gid:",
        expect: "\t0\t102\t101\t102",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setresgid(0,0,0)",
        fn: function() -> Error {
            return syscall::setresgid(0, 0, 0)
        },
        filter: "Gid:",
        expect: "\t0\t0\t0\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setresuid(1,0,2)",
        fn: function() -> Error {
            return syscall::setresuid(1, 0, 2)
        },
        filter: "Uid:",
        expect: "\t1\t0\t2\t0",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setresuid(0,2,1)",
        fn: function() -> Error {
            return syscall::setresuid(0, 2, 1)
        },
        filter: "Uid:",
        expect: "\t0\t2\t1\t2",
    }, struct { call: string, fn: () -> Error, filter: string, expect: string } {
        call: "Setresuid(0,0,0)",
        fn: function() -> Error {
            return syscall::setresuid(0, 0, 0)
        },
        filter: "Uid:",
        expect: "\t0\t0\t0\t0",
    }]
    for (i, v) in vs {
        {
            let err = v.fn()
            if err != nil {
                t.common.errorf("[%d] %q failed: %v", i, v.call, err)
                continue
            }
        }
        {
            let err = compare_status(v.filter, v.expect)
            if err != nil {
                t.common.errorf("[%d] %q comparison: %v", i, v.call, err)
            }
        }
    }
}
