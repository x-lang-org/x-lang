// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/lockedfile_plan9.go
module lockedfile

import io.fs
import math.rand
import os
import strings
import time

// Opening an exclusive-use file returns an error.
// The expected error strings are:
// - "open/create -- file is locked" (cwfs, kfs)
// - "exclusive lock" (fossil)
// - "exclusive use file already open" (ramfs)
let locked_err_strings = ([string; 3]) { "file is locked", "exclusive lock", "exclusive use file already open" }

// Even though plan9 doesn't support the Lock/RLock/Unlock functions to
// manipulate already-open files, IsLocked is still meaningful: os.OpenFile
// itself may return errors that indicate that a file with the ModeExclusive bit
// set is already open.
function is_locked(err: Error) -> boolean {
    let s = err.error()
    for frag in locked_err_strings {
        if strings::contains(s, frag) {
            return true
        }
    }
    return false
}

function open_file_inner(name: string, flag: integer, perm: fs::FileMode) -> (&os::File, Error) {
    {
        let (fi, err) = os::stat(name)
        if err == nil {
            if fi.mode() & fs::MODE_EXCLUSIVE == 0 {
                {
                    let err = os::chmod(name, fi.mode() | fs::MODE_EXCLUSIVE)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
        } else if not os::is_not_exist(err) {
            return (nil, err)
        }
    }
    let mutable next_sleep = 1 * time::MILLISECOND
    const MAX_SLEEP = 500 * time::MILLISECOND
    loop {
        let (f, err) = os::open_file(name, flag, perm | fs::MODE_EXCLUSIVE)
        if err == nil {
            return (f, nil)
        }
        if not is_locked(err) {
            return (nil, err)
        }
        time::sleep(next_sleep)
        next_sleep += next_sleep
        if next_sleep > MAX_SLEEP {
            next_sleep = MAX_SLEEP
        }
        next_sleep += ((0.1 * rand::float64_val() - 0.05) * (next_sleep as float)) as time::Duration
    }
}

function close_file(mutable f: &os::File) -> Error {
    return f.close()
}
