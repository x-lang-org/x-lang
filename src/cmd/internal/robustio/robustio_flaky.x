// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows || darwin

// Translated from go1.27.5 src/cmd/internal/robustio/robustio_flaky.go
module robustio

import errors
import math.rand
import os
import syscall
import time

const ARBITRARY_TIMEOUT = 2000 * time::MILLISECOND

// retry retries ephemeral errors from f up to an arbitrary timeout
// to work around filesystem flakiness on Windows and Darwin.
function retry(f: () -> (Error, boolean)) -> Error {
    let mutable best_err: Error = nil
    let mutable lowest_errno: syscall::Errno = 0
    let mutable start = time::Time {}
    let mutable next_sleep: time::Duration = 1 * time::MILLISECOND
    loop {
        let (err, may_retry) = f()
        if err == nil or not may_retry {
            return err
        }
        {
            let (errno, ok) = errors::as_type<syscall::Errno>(err)
            if ok and (lowest_errno == 0 or errno < lowest_errno) {
                best_err = err
                lowest_errno = errno
            } else if best_err == nil {
                best_err = err
            }
        }
        if start.is_zero() {
            start = time::now()
        } else {
            {
                let d = time::since(start) + next_sleep
                if d >= ARBITRARY_TIMEOUT {
                    break
                }
            }
        }
        time::sleep(next_sleep)
        next_sleep += rand::int63n(next_sleep as int64) as time::Duration
    }
    return best_err
}

// rename_inner is like os.Rename, but retries ephemeral errors.
// On Windows it wraps os.Rename, which (as of 2019-06-04) uses MoveFileEx with
// MOVEFILE_REPLACE_EXISTING.
// Windows also provides a different system call, ReplaceFile,
// that provides similar semantics, but perhaps preserves more metadata. (The
// documentation on the differences between the two is very sparse.)
// Empirical error rates with MoveFileEx are lower under modest concurrency, so
// for now we're sticking with what the os package already provides.
function rename_inner(oldpath: string, newpath: string) -> Error {
    return retry(function() -> (Error, boolean) {
        let mutable err: Error = nil
        err = os::rename(oldpath, newpath)
        return (err, is_ephemeral_error(err))
    })
}

// read_file_inner is like os.ReadFile, but retries ephemeral errors.
function read_file_inner(filename: string) -> ([byte], Error) {
    let mutable b: [byte] = nil
    let err = retry(function() -> (Error, boolean) {
        let mutable err: Error = nil
        (b, err) = os::read_file(filename)
        return (err, is_ephemeral_error(err) and not errors::is(err, ERR_FILE_NOT_FOUND))
    })
    return (b, err)
}

function remove_all_inner(path: string) -> Error {
    return retry(function() -> (Error, boolean) {
        let mutable err: Error = nil
        err = os::remove_all(path)
        return (err, is_ephemeral_error(err))
    })
}
