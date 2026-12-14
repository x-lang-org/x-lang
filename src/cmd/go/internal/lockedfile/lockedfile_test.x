// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// js and wasip1 do not support inter-process file locking.
//
//go:build !js && !wasip1

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/lockedfile_test.go
module lockedfile_test

import fmt
import internal.testenv
import os
import path.filepath
import testing
import time
import cmd.go.internal.lockedfile

const QUIESCENT = 10 * time::MILLISECOND

const PROBABLY_STILL_BLOCKED = 10 * time::SECOND

function must_block(mutable t: &testing::T, desc: string, f: () -> unit) -> (&testing::T) -> unit {
    t.common.helper()
    let done = Channel<struct {}>::new()
    concurrently { function() {
        f()
        done.close()
    }() }
    let mutable timer = time::new_timer(QUIESCENT)
    defer timer.stop()
    wait race {
        done.receive() => {
            t.common.fatalf("%s unexpectedly did not block", desc)
        }
        timer.c.receive() => {
        }
    }
    return function(mutable t: &testing::T) {
        let mutable log_timer = time::new_timer(QUIESCENT)
        defer log_timer.stop()
        wait race {
            log_timer.c.receive() => {
                t.common.helper()
                t.common.logf("%s is unexpectedly still blocked after %v", desc, QUIESCENT)
                done.receive()
            }
            done.receive() => {
            }
        }
    }
}

export function test_mutex_excludes(mutable t: &testing::T) {
    t.parallel()
    let path = filepath::join(t.common.temp_dir(), "lock")
    let mutable mu = lockedfile::mutex_at(path)
    t.common.logf("mu := MutexAt(_)")
    let (unlock, err) = mu.lock()
    if err != nil {
        t.common.fatalf("mu.Lock: %v", err)
    }
    t.common.logf("unlock, _  := mu.Lock()")
    let mutable mu2 = lockedfile::mutex_at(mu.path)
    t.common.logf("mu2 := MutexAt(mu.Path)")
    let wait = must_block(t, "mu2.Lock()", function() {
        let (unlock2, err) = mu2.lock()
        if err != nil {
            t.common.errorf("mu2.Lock: %v", err)
            return
        }
        t.common.logf("unlock2, _ := mu2.Lock()")
        t.common.logf("unlock2()")
        unlock2()
    })
    t.common.logf("unlock()")
    unlock()
    wait(t)
}

export function test_read_waits_for_lock(mutable t: &testing::T) {
    t.parallel()
    let path = filepath::join(t.common.temp_dir(), "timestamp.txt")
    let (mutable f, mutable err) = lockedfile::create(path)
    if err != nil {
        t.common.fatalf("Create: %v", err)
    }
    defer f.close()
    const PART1 = "part 1\n"
    const PART2 = "part 2\n"
    (_, err) = f.os_file.file.write_string(PART1)
    if err != nil {
        t.common.fatalf("WriteString: %v", err)
    }
    t.common.logf("WriteString(%q) = <nil>", PART1)
    let wait = must_block(t, "Read", function() {
        let (b, err) = lockedfile::read(path)
        if err != nil {
            t.common.errorf("Read: %v", err)
            return
        }
        const WANT = PART1 + PART2
        let got = b as string
        if got == WANT {
            t.common.logf("Read(_) = %q", got)
        } else {
            t.common.errorf("Read(_) = %q, _; want %q", got, WANT)
        }
    })
    (_, err) = f.os_file.file.write_string(PART2)
    if err != nil {
        t.common.errorf("WriteString: %v", err)
    } else {
        t.common.logf("WriteString(%q) = <nil>", PART2)
    }
    f.close()
    wait(t)
}

export function test_can_lock_existing_file(mutable t: &testing::T) {
    t.parallel()
    let path = filepath::join(t.common.temp_dir(), "existing.txt")
    {
        let err = os::write_file(path, "ok" as [byte], 0o777)
        if err != nil {
            t.common.fatalf("os.WriteFile: %v", err)
        }
    }
    let (mutable f, err) = lockedfile::edit(path)
    if err != nil {
        t.common.fatalf("first Edit: %v", err)
    }
    let wait = must_block(t, "Edit", function() {
        let (mutable other, err) = lockedfile::edit(path)
        if err != nil {
            t.common.errorf("second Edit: %v", err)
        }
        other.close()
    })
    f.close()
    wait(t)
}

// test_spurious_edeadlk verifies that the spurious EDEADLK reported in
// https://golang.org/issue/32817 no longer occurs.
export function test_spurious_edeadlk(mutable t: &testing::T) {
    let dir_var = t.common.name() + "DIR"
    {
        let dir = os::getenv(dir_var)
        if dir != "" {
            let (mutable b, mutable err) = lockedfile::edit(filepath::join(dir, "B"))
            if err != nil {
                t.common.fatal(err)
            }
            defer b.close()
            {
                let err = os::write_file(filepath::join(dir, "locked"), "ok" as [byte], 0o666)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable a: &lockedfile::File = nil
            (a, err) = lockedfile::edit(filepath::join(dir, "A"))
            if err != nil {
                t.common.fatal(err)
            }
            defer a.close()
            return
        }
    }
    let dir = t.common.temp_dir()
    let (mutable a, err) = lockedfile::edit(filepath::join(dir, "A"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + t.common.name() + "$")
    cmd.env = os::environ().appending(fmt::sprintf("%s=%s", dir_var, dir))
    let q_done = Channel<struct {}>::new()
    let wait_q = must_block(t, "Edit A and B in subprocess", function() {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("%v:\n%s", err, out)
        }
        q_done.close()
    })
    label 'locked:
    loop {
        {
            let (_, err) = os::stat(filepath::join(dir, "locked"))
            if not os::is_not_exist(err) {
                break 'locked
            }
        }
        let mutable timer = time::new_timer(1 * time::MILLISECOND)
        wait race {
            q_done.receive() => {
                timer.stop()
                break 'locked
            }
            timer.c.receive() => {
            }
        }
    }
    let wait_p2 = must_block(t, "Edit B", function() {
        let (mutable b, err) = lockedfile::edit(filepath::join(dir, "B"))
        if err != nil {
            t.common.error(err)
            return
        }
        b.close()
    })
    a.close()
    wait_q(t)
    wait_p2(t)
}
