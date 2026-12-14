// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The working directory in Plan 9 is effectively per P, so different
// goroutines and even the same goroutine as it's rescheduled on
// different Ps can see different working directories.
//
// Instead, track a Go process-wide intent of the current working directory,
// and switch to it at important points.

// Translated from go1.27.5 src/syscall/pwd_plan9.go
module syscall

import runtime
import sync
import unsafe as _

let mutable wdmu: sync::Mutex

//go:linkname wd_set syscall.wdSet
let mutable wd_set: boolean

//go:linkname wd_str syscall.wdStr
let mutable wd_str: string

//go:linkname fixwd syscall.Fixwd
// Ensure current working directory seen by this task matches
// the most recent `chdir` called in any task. It's called internally
// before executing any syscall which uses a relative pathname. Must
// be called with the task locked to the OS thread, to prevent
// rescheduling on a different thread (potentially with a different
// working directory) before the syscall is executed.
export function fixwd() {
    wdmu.lock()
    defer wdmu.unlock()
    fixwd_locked()
}

//go:linkname fixwd_locked syscall.fixwdLocked
function fixwd_locked() {
    if not wd_set {
        return
    }
    let (wd, _) = getwd_inner()
    if wd == wd_str {
        return
    }
    {
        let err = chdir_inner(wd_str)
        if err != nil {
            return
        }
    }
}

//go:linkname fixwd_inner syscall.fixwd
// If any of the paths is relative, call Fixwd and return true
// (locked to OS thread). Otherwise return false.
function fixwd_inner(paths: [string]...) -> boolean {
    for path in paths {
        if path != "" and path[0] != '/' and path[0] != '#' {
            runtime::lock_os_thread()
            fixwd()
            return true
        }
    }
    return false
}

//go:linkname getwd_inner syscall.getwd
// task-specific getwd
function getwd_inner() -> (string, Error) {
    let mutable err: Error = nil
    let mutable fd: integer = 0
    (fd, err) = open_inner(".", O_RDONLY)
    if err != nil {
        return ("", err)
    }
    defer close(fd)
    return fd2path(fd)
}

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    let mutable wd: string = ""
    let mutable err: Error = nil
    wdmu.lock()
    defer wdmu.unlock()
    if wd_set {
        return (wd_str, nil)
    }
    (wd, err) = getwd_inner()
    if err != nil {
        return (wd, err)
    }
    wd_set = true
    wd_str = wd
    return (wd, nil)
}

//go:linkname chdir syscall.Chdir
export function chdir(path: string) -> Error {
    if fixwd_inner(path) {
        defer runtime::unlock_os_thread()
    }
    wdmu.lock()
    defer wdmu.unlock()
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    {
        let err = chdir_inner(path)
        if err != nil {
            return err
        }
    }
    let (wd, err) = getwd_inner()
    if err != nil {
        return err
    }
    wd_set = true
    wd_str = wd
    return nil
}
