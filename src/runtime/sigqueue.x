// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements runtime support for signal handling.
//
// Most synchronization primitives are not available from
// the signal handler (it cannot block, allocate memory, or use locks)
// so the handler communicates with a processing goroutine
// via struct sig, below.
//
// sigsend is called by the signal handler to queue a new signal.
// signal_recv is called by the Go program to receive a newly queued signal.
//
// Synchronization between sigsend and signal_recv is based on the sig.state
// variable. It can be in three states:
// * sigReceiving means that signal_recv is blocked on sig.Note and there are
//   no new pending signals.
// * sigSending means that sig.mask *may* contain new pending signals,
//   signal_recv can't be blocked in this state.
// * sigIdle means that there are no new pending signals and signal_recv is not
//   blocked.
//
// Transitions between states are done atomically with CAS.
//
// When signal_recv is unblocked, it resets sig.Note and rechecks sig.mask.
// If several sigsends and signal_recv execute concurrently, it can lead to
// unnecessary rechecks of sig.mask, but it cannot lead to missed signals
// nor deadlocks.
//go:build !plan9

// Translated from go1.27.5 src/runtime/sigqueue.go
module runtime

import internal.runtime.atomic
import unsafe as _

// sig handles communication between the signal handler and os/signal.
// Other than the inuse and recv fields, the fields are accessed atomically.
// The wanted and ignored fields are only written by one task at
// a time; access is controlled by the handlers Mutex in os/signal.
// The fields are only read by that one task and by the signal handler.
// We access them atomically to minimize the race between setting them
// in the task calling os/signal and the signal handler,
// which may be running in a different thread. That race is unavoidable,
// as there is no connection between handling a signal and receiving one,
// but atomic instructions should minimize it.
let mutable sig: struct { note: Note, mask: [uint32; (NSIG + 31) / 32], wanted: [uint32; (NSIG + 31) / 32], ignored: [uint32; (NSIG + 31) / 32], recv: [uint32; (NSIG + 31) / 32], state: atomic::Uint32, delivering: atomic::Uint32, inuse: boolean }

const SIG_IDLE = 0

const SIG_RECEIVING = 1

const SIG_SENDING = 2

// sigsend delivers a signal from sighandler to the internal signal delivery queue.
// It reports whether the signal was sent. If not, the caller typically crashes the program.
// It runs from the signal handler, so it's limited in what it can do.
function sigsend(s: uint32) -> boolean {
    let bit = (1 as uint32) << ((s & 31) as uint)
    if s >= (32 * sig.wanted.length()) as uint32 {
        return false
    }
    sig.delivering.add(1)
    {
        let w = atomic::load(&sig.wanted[s / 32])
        if w & bit == 0 {
            sig.delivering.add(-1)
            return false
        }
    }
    loop {
        let mask = sig.mask[s / 32]
        if mask & bit != 0 {
            sig.delivering.add(-1)
            return true
        }
        if atomic::cas(&sig.mask[s / 32], mask, mask | bit) {
            break
        }
    }
    label 'send:
    loop {
        when sig.state.load() is {
            SIG_IDLE => {
                if sig.state.compare_and_swap(SIG_IDLE, SIG_SENDING) {
                    break 'send
                }
            }
            SIG_SENDING => {
                break 'send
            }
            SIG_RECEIVING => {
                if sig.state.compare_and_swap(SIG_RECEIVING, SIG_IDLE) {
                    if GOOS == "darwin" or GOOS == "ios" {
                        sig_note_wakeup(&sig.note)
                        break 'send
                    }
                    notewakeup(&sig.note)
                    break 'send
                }
            }
            _ => {
                throw("sigsend: inconsistent state")
            }
        }
    }
    sig.delivering.add(-1)
    return true
}

// Called to receive the next queued signal.
// Must only be called from a single task at a time.
//go:linkname signal_recv os/signal.signal_recv
function signal_recv() -> uint32 {
    loop {
        {
            let mutable i = 0 as uint32
            while i < NSIG {
                if sig.recv[i / 32] & (1 << (i & 31)) != 0 {
                    sig.recv[i / 32] &= ~(1 << (i & 31))
                    return i
                }
                i += 1
            }
        }
        label 'receive:
        loop {
            when sig.state.load() is {
                SIG_IDLE => {
                    if sig.state.compare_and_swap(SIG_IDLE, SIG_RECEIVING) {
                        if GOOS == "darwin" or GOOS == "ios" {
                            sig_note_sleep(&sig.note)
                            break 'receive
                        }
                        notetsleepg(&sig.note, -1)
                        noteclear(&sig.note)
                        break 'receive
                    }
                }
                SIG_SENDING => {
                    if sig.state.compare_and_swap(SIG_SENDING, SIG_IDLE) {
                        break 'receive
                    }
                }
                _ => {
                    throw("signal_recv: inconsistent state")
                }
            }
        }
        for i in 0..<sig.mask.length() {
            sig.recv[i] = atomic::xchg(&sig.mask[i], 0)
        }
    }
}

// signal_wait_until_idle waits until the signal delivery mechanism is idle.
// This is used to ensure that we do not drop a signal notification due
// to a race between disabling a signal and receiving a signal.
// This assumes that signal delivery has already been disabled for
// the signal(s) in question, and here we are just waiting to make sure
// that all the signals have been delivered to the user channels
// by the os/signal package.
//go:linkname signal_wait_until_idle os/signal.signalWaitUntilIdle
function signal_wait_until_idle() {
    while sig.delivering.load() != 0 {
        gosched()
    }
    while sig.state.load() != SIG_RECEIVING {
        gosched()
    }
}

// Must only be called from a single task at a time.
//go:linkname signal_enable os/signal.signal_enable
function signal_enable(s: uint32) {
    if not sig.inuse {
        sig.inuse = true
        if GOOS == "darwin" or GOOS == "ios" {
            sig_note_setup(&sig.note)
        } else {
            noteclear(&sig.note)
        }
    }
    if s >= (sig.wanted.length() * 32) as uint32 {
        return
    }
    let mutable w = sig.wanted[s / 32]
    w |= 1 << (s & 31)
    atomic::store(&sig.wanted[s / 32], w)
    let mutable i = sig.ignored[s / 32]
    i &= ~(1 << (s & 31))
    atomic::store(&sig.ignored[s / 32], i)
    sigenable(s)
}

// Must only be called from a single task at a time.
//go:linkname signal_disable os/signal.signal_disable
function signal_disable(s: uint32) {
    if s >= (sig.wanted.length() * 32) as uint32 {
        return
    }
    sigdisable(s)
    let mutable w = sig.wanted[s / 32]
    w &= ~(1 << (s & 31))
    atomic::store(&sig.wanted[s / 32], w)
}

// Must only be called from a single task at a time.
//go:linkname signal_ignore os/signal.signal_ignore
function signal_ignore(s: uint32) {
    if s >= (sig.wanted.length() * 32) as uint32 {
        return
    }
    sigignore(s)
    let mutable w = sig.wanted[s / 32]
    w &= ~(1 << (s & 31))
    atomic::store(&sig.wanted[s / 32], w)
    let mutable i = sig.ignored[s / 32]
    i |= 1 << (s & 31)
    atomic::store(&sig.ignored[s / 32], i)
}

//go:linkname sig_init_ignored runtime.sigInitIgnored
// sig_init_ignored marks the signal as already ignored. This is called at
// program start by initsig. In a shared library initsig is called by
// libpreinit, so the runtime may not be initialized yet.
//go:nosplit
function sig_init_ignored(s: uint32) {
    let mutable i = sig.ignored[s / 32]
    i |= 1 << (s & 31)
    atomic::store(&sig.ignored[s / 32], i)
}

// Checked by signal handlers.
//go:linkname signal_ignored os/signal.signal_ignored
function signal_ignored(s: uint32) -> boolean {
    let i = atomic::load(&sig.ignored[s / 32])
    return i & (1 << (s & 31)) != 0
}
