// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Process etc.

// X 0.0.3 — src/os/proc.x
module os

import internal.testlog
import runtime
import syscall
import unsafe as _

//x:linkname args os.Args
// args hold the command-line arguments, starting with the program name.
export let mutable args: [string]

function init() {
    if runtime::GOOS == "windows" {
        return
    }
    args = runtime_args()
}

extern function runtime_args() -> [string]

//x:linkname getuid os.Getuid
// getuid returns the numeric user id of the caller.
// On Windows, it returns -1.
export function getuid() -> integer {
    return syscall::getuid()
}

//x:linkname geteuid os.Geteuid
// geteuid returns the numeric effective user id of the caller.
// On Windows, it returns -1.
export function geteuid() -> integer {
    return syscall::geteuid()
}

//x:linkname getgid os.Getgid
// getgid returns the numeric group id of the caller.
// On Windows, it returns -1.
export function getgid() -> integer {
    return syscall::getgid()
}

//x:linkname getegid os.Getegid
// getegid returns the numeric effective group id of the caller.
// On Windows, it returns -1.
export function getegid() -> integer {
    return syscall::getegid()
}

//x:linkname getgroups os.Getgroups
// getgroups returns a list of the numeric ids of groups that the caller belongs to.
// On Windows, it returns `syscall::EWINDOWS`. See the [os/user] package
// for a possible alternative.
export function getgroups() -> ([integer], Error) {
    let (gids, e) = syscall::getgroups()
    return (gids, new_syscall_error("getgroups", e))
}

//x:linkname exit os.Exit
// exit causes the current program to exit with the given status code.
// Conventionally, code zero indicates success, non-zero an error.
// The program terminates immediately; deferred functions are not run.
// For portability, the status code should be in the range [0, 125].
export function exit(code: integer) {
    if code == 0 and testlog::panic_on_exit0() {
        panic("unexpected call to os.Exit(0) during test")
    }
    runtime_before_exit(code)
    syscall::exit(code)
}

//x:linkname runtime_before_exit os.runtime_beforeExit
extern function runtime_before_exit(exit_code: integer)
