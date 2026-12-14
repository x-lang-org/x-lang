// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !plan9 && !wasip1

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/internal/filelock/filelock_test.go
module filelock_test

import fmt
import internal.testenv
import os
import path.filepath
import runtime
import testing
import time
import cmd.go.internal.lockedfile.internal.filelock

function lock(mutable t: &testing::T, mutable f: &os::File) {
    t.common.helper()
    let err = filelock::lock(f)
    t.common.logf("Lock(fd %d) = %v", f.fd(), err)
    if err != nil {
        t.common.fail()
    }
}

function r_lock(mutable t: &testing::T, mutable f: &os::File) {
    t.common.helper()
    let err = filelock::r_lock(f)
    t.common.logf("RLock(fd %d) = %v", f.fd(), err)
    if err != nil {
        t.common.fail()
    }
}

function unlock(mutable t: &testing::T, mutable f: &os::File) {
    t.common.helper()
    let err = filelock::unlock(f)
    t.common.logf("Unlock(fd %d) = %v", f.fd(), err)
    if err != nil {
        t.common.fail()
    }
}

function must_temp_file(mutable t: &testing::T) -> (&os::File, () -> unit) {
    let mutable f: &os::File = nil
    t.common.helper()
    let base = filepath::base(t.common.name())
    let mutable err: Error = nil
    (f, err) = os::create_temp("", base)
    if err != nil {
        t.common.fatalf("os.CreateTemp(\"\", %q) = %v", base, err)
    }
    t.common.logf("fd %d = %s", f.fd(), f.name())
    return (f, function() {
        f.close()
        os::remove(f.name())
    })
}

function must_open(mutable t: &testing::T, name: string) -> &os::File {
    t.common.helper()
    let (mutable f, err) = os::open_file(name, os::O_RDWR, 0)
    if err != nil {
        t.common.fatalf("os.OpenFile(%q) = %v", name, err)
    }
    t.common.logf("fd %d = os.OpenFile(%q)", f.fd(), name)
    return f
}

const QUIESCENT = 10 * time::MILLISECOND

const PROBABLY_STILL_BLOCKED = 10 * time::SECOND

function must_block(mutable t: &testing::T, op: string, mutable f: &os::File) -> (&testing::T) -> unit {
    t.common.helper()
    let desc = fmt::sprintf("%s(fd %d)", op, f.fd())
    let done = Channel<struct {}>::new()
    concurrently { function() {
        t.common.helper()
        when op is {
            "Lock" => {
                lock(t, f)
            }
            "RLock" => {
                r_lock(t, f)
            }
            _ => {
                panic("invalid op: " + op)
            }
        }
        done.close()
    }() }
    wait race {
        done.receive() => {
            t.common.fatalf("%s unexpectedly did not block", desc)
            return nil
        }
        time::after(QUIESCENT).receive() => {
            t.common.logf("%s is blocked (as expected)", desc)
            return function(mutable t: &testing::T) {
                t.common.helper()
                wait race {
                    time::after(PROBABLY_STILL_BLOCKED).receive() => {
                        t.common.fatalf("%s is unexpectedly still blocked", desc)
                    }
                    done.receive() => {
                    }
                }
            }
        }
    }
}

export function test_lock_excludes_lock(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, remove) = must_temp_file(t)
    defer remove()
    let mutable other = must_open(t, f.name())
    defer other.close()
    lock(t, f)
    let lock_other = must_block(t, "Lock", other)
    unlock(t, f)
    lock_other(t)
    unlock(t, other)
}

export function test_lock_excludes_r_lock(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, remove) = must_temp_file(t)
    defer remove()
    let mutable other = must_open(t, f.name())
    defer other.close()
    lock(t, f)
    let r_lock_other = must_block(t, "RLock", other)
    unlock(t, f)
    r_lock_other(t)
    unlock(t, other)
}

export function test_r_lock_excludes_only_lock(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, remove) = must_temp_file(t)
    defer remove()
    r_lock(t, f)
    let mutable f2 = must_open(t, f.name())
    defer f2.close()
    let mutable do_unlock_tf = false
    when runtime::GOOS is {
        "aix" | "solaris" => {
            let lock_f2 = must_block(t, "RLock", f2)
            unlock(t, f)
            lock_f2(t)
        }
        _ => {
            r_lock(t, f2)
            do_unlock_tf = true
        }
    }
    let mutable other = must_open(t, f.name())
    defer other.close()
    let lock_other = must_block(t, "Lock", other)
    unlock(t, f2)
    if do_unlock_tf {
        unlock(t, f)
    }
    lock_other(t)
    unlock(t, other)
}

export function test_lock_not_dropped_by_exec_command(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let (mutable f, remove) = must_temp_file(t)
    defer remove()
    lock(t, f)
    let mutable other = must_open(t, f.name())
    defer other.close()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^$")
    {
        let err = cmd.run()
        if err != nil {
            t.common.fatalf("exec failed: %v", err)
        }
    }
    let lock_other = must_block(t, "Lock", other)
    unlock(t, f)
    lock_other(t)
    unlock(t, other)
}
