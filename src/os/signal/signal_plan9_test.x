// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/signal/signal_plan9_test.go
module signal

import internal.strconv
import os
import runtime
import syscall
import testing
import time
import unsafe as _

//go:linkname wait_sig os/signal.waitSig
function wait_sig(mutable t: &testing::T, c: Channel<os::Signal>, sig: os::Signal) {
    wait race {
        let s = c.receive() => {
            if s != sig {
                t.fatalf("signal was %v, want %v", s, sig)
            }
        }
        time::after(1 * time::SECOND).receive() => {
            t.fatalf("timeout waiting for %v", sig)
        }
    }
}

//go:linkname test_signal os/signal.TestSignal
// Test that basic signal handling works.
export function test_signal(mutable t: &testing::T) {
    let c = Channel<os::Signal>::new(1)
    notify(c, "hangup" as syscall::Note)
    defer stop(c)
    t.logf("hangup...")
    post_note(syscall::getpid(), "hangup")
    wait_sig(t, c, "hangup" as syscall::Note)
    let c1 = Channel<os::Signal>::new(1)
    notify(c1)
    t.logf("alarm...")
    post_note(syscall::getpid(), "alarm")
    wait_sig(t, c1, "alarm" as syscall::Note)
    t.logf("hangup...")
    post_note(syscall::getpid(), "hangup")
    wait_sig(t, c1, "hangup" as syscall::Note)
    t.logf("hangup...")
    post_note(syscall::getpid(), "hangup")
    wait_sig(t, c1, "hangup" as syscall::Note)
    wait_sig(t, c, "hangup" as syscall::Note)
}

//go:linkname test_stress os/signal.TestStress
export function test_stress(t: &testing::T) {
    let mutable dur = 3 * time::SECOND
    if testing::short() {
        dur = 100 * time::MILLISECOND
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let done = Channel<boolean>::new()
    let finished = Channel<boolean>::new()
    concurrently { function() {
        let sig = Channel<os::Signal>::new(1)
        notify(sig, "alarm" as syscall::Note)
        defer stop(sig)
        label 'loop:
        loop {
            wait race {
                sig.receive() => {
                }
                done.receive() => {
                    break 'loop
                }
            }
        }
        finished.send(true)
    }() }
    concurrently { function() {
        label 'loop:
        loop {
            wait race {
                done.receive() => {
                    break 'loop
                }
                _ => {
                    post_note(syscall::getpid(), "alarm")
                    runtime::gosched()
                }
            }
        }
        finished.send(true)
    }() }
    time::sleep(dur)
    done.close()
    finished.receive()
    finished.receive()
    time::sleep(10 * time::MILLISECOND)
}

//go:linkname test_stop os/signal.TestStop
// Test that Stop cancels the channel's registrations.
export function test_stop(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    let sigs = ["alarm", "hangup"]
    for sig in sigs {
        if sig != "hangup" {
            post_note(syscall::getpid(), sig)
        }
        time::sleep(100 * time::MILLISECOND)
        let c = Channel<os::Signal>::new(1)
        notify(c, sig as syscall::Note)
        defer stop(c)
        post_note(syscall::getpid(), sig)
        wait_sig(t, c, sig as syscall::Note)
        stop(c)
        wait race {
            let s = c.receive() => {
                t.fatalf("unexpected signal %v", s)
            }
            time::after(100 * time::MILLISECOND).receive() => {
            }
        }
        if sig != "hangup" {
            post_note(syscall::getpid(), sig)
        }
        wait race {
            let s = c.receive() => {
                t.fatalf("unexpected signal %v", s)
            }
            time::after(100 * time::MILLISECOND).receive() => {
            }
        }
    }
}

//go:linkname post_note os/signal.postNote
function post_note(pid: integer, note: string) -> Error {
    let (mutable f, mutable err) = os::open_file("/proc/" + strconv::itoa(pid) + "/note", os::O_WRONLY, 0)
    if err != nil {
        return err
    }
    defer f.close()
    (_, err) = f.write(note as [byte])
    return err
}
