// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/signal/signal.go
module signal

import context
import os
import slices
import sync
import time
import unsafe as _

let mutable handlers: struct { export mutex: sync::Mutex, m: {Channel<os::Signal>: &Handler}, ref: [int64; NUM_SIG], stopping: [Stopping] }

struct Stopping {
    c: Channel<os::Signal>,
    h: &Handler,
}

struct Handler {
    mask: [uint32; (NUM_SIG + 31) / 32],
}

function (h: &Handler).want(sig: integer) -> boolean {
    return (h.mask[sig / 32] >> ((sig & 31) as uint)) & 1 != 0
}

function (mutable h: &Handler).set(sig: integer) {
    h.mask[sig / 32] |= 1 << ((sig & 31) as uint)
}

function (mutable h: &Handler).clear(sig: integer) {
    h.mask[sig / 32] &= ~(1 << ((sig & 31) as uint))
}

// Stop relaying the signals, sigs, to any channels previously registered to
// receive them and either reset the signal handlers to their original values
// (action=disableSignal) or ignore the signals (action=ignoreSignal).
function cancel(sigs: [os::Signal], action: (integer) -> unit) {
    handlers.mutex.lock()
    defer handlers.mutex.unlock()
    let remove = function(n: integer) {
        if n < 0 {
            return
        }
        let zerohandler = Handler {}
        for (c, h) in handlers.m {
            if h.want(n) {
                handlers.ref[n] -= 1
                h.clear(n)
                if h.mask == zerohandler.mask {
                    handlers.m.remove(c)
                }
            }
        }
        action(n)
    }
    if sigs.length() == 0 {
        {
            let mutable n = 0
            while n < NUM_SIG {
                remove(n)
                n += 1
            }
        }
    } else {
        for s in sigs {
            remove(signum(s))
        }
    }
}

//go:linkname ignore os/signal.Ignore
// ignore causes the provided signals to be ignored. If they are received by
// the program, nothing will happen. Ignore undoes the effect of any prior
// calls to `notify` for the provided signals.
// If no signals are provided, all incoming signals will be ignored.
export function ignore(sig: [os::Signal]...) {
    cancel(sig, ignore_signal)
}

//go:linkname ignored os/signal.Ignored
// ignored reports whether sig is currently ignored.
export function ignored(sig: os::Signal) -> boolean {
    let sn = signum(sig)
    return sn >= 0 and signal_ignored(sn)
}

//go:linkname watch_signal_loop_once os/signal.watchSignalLoopOnce
// watch_signal_loop_once guards calling the conditionally
// initialized watchSignalLoop. If watchSignalLoop is non-nil,
// it will be run in a task lazily once Notify is invoked.
// See Issue 21576.
let mutable watch_signal_loop_once: sync::Once

//go:linkname watch_signal_loop os/signal.watchSignalLoop
let mutable watch_signal_loop: () -> unit

//go:linkname notify os/signal.Notify
// notify causes package signal to relay incoming signals to c.
// If no signals are provided, all incoming signals will be relayed to c.
// Otherwise, just the provided signals will.
// Package signal will not block sending to c: the caller must ensure
// that c has sufficient buffer space to keep up with the expected
// signal rate. For a channel used for notification of just one signal value,
// a buffer of size 1 is sufficient.
// It is allowed to call Notify multiple times with the same channel:
// each call expands the set of signals sent to that channel.
// The only way to remove signals from the set is to call `stop`.
// It is allowed to call Notify multiple times with different channels
// and the same signals: each channel receives copies of incoming
// signals independently.
export function notify(c: Channel<os::Signal>, sig: [os::Signal]...) {
    if c == nil {
        panic("os/signal: Notify using nil channel")
    }
    handlers.mutex.lock()
    defer handlers.mutex.unlock()
    let get_handler = function() -> &Handler {
        let mutable h = handlers.m[c]
        if h == nil {
            if handlers.m == nil {
                handlers.m = ({Channel<os::Signal>: &Handler})::new()
            }
            h = &Handler {}
            handlers.m[c] = h
        }
        return h
    }
    let add = function(n: integer) {
        if n < 0 {
            return
        }
        let mutable h = get_handler()
        if not h.want(n) {
            h.set(n)
            if handlers.ref[n] == 0 {
                enable_signal(n)
                watch_signal_loop_once.do(function() {
                    if watch_signal_loop != nil {
                        concurrently { watch_signal_loop() }
                    }
                })
            }
            handlers.ref[n] += 1
        }
    }
    if sig.length() == 0 {
        {
            let mutable n = 0
            while n < NUM_SIG {
                add(n)
                n += 1
            }
        }
    } else {
        for s in sig {
            add(signum(s))
        }
    }
}

//go:linkname reset os/signal.Reset
// reset undoes the effect of any prior calls to `notify` for the provided
// signals.
// If no signals are provided, all signal handlers will be reset.
export function reset(sig: [os::Signal]...) {
    cancel(sig, disable_signal)
}

//go:linkname stop os/signal.Stop
// stop causes package signal to stop relaying incoming signals to c.
// It undoes the effect of all prior calls to `notify` using c.
// When Stop returns, it is guaranteed that c will receive no more signals.
export function stop(c: Channel<os::Signal>) {
    handlers.mutex.lock()
    let mutable h = handlers.m[c]
    if h == nil {
        handlers.mutex.unlock()
        return
    }
    handlers.m.remove(c)
    {
        let mutable n = 0
        while n < NUM_SIG {
            if h.want(n) {
                handlers.ref[n] -= 1
                if handlers.ref[n] == 0 {
                    disable_signal(n)
                }
            }
            n += 1
        }
    }
    handlers.stopping = handlers.stopping.appending(Stopping { c: c, h: h })
    handlers.mutex.unlock()
    signal_wait_until_idle()
    handlers.mutex.lock()
    for (i, s) in handlers.stopping {
        if s.c == c {
            handlers.stopping = slices::delete(handlers.stopping, i, i + 1)
            break
        }
    }
    handlers.mutex.unlock()
}

//go:linkname signal_wait_until_idle os/signal.signalWaitUntilIdle
// Wait until there are no more signals waiting to be delivered.
// Defined by the runtime package.
extern function signal_wait_until_idle()

function process(sig: os::Signal) {
    let n = signum(sig)
    if n < 0 {
        return
    }
    handlers.mutex.lock()
    defer handlers.mutex.unlock()
    for (c, h) in handlers.m {
        if h.want(n) {
            wait race {
                c.send(sig) => {
                }
                _ => {
                }
            }
        }
    }
    for d in handlers.stopping {
        if d.h.want(n) {
            wait race {
                d.c.send(sig) => {
                }
                _ => {
                }
            }
        }
    }
}

//go:linkname notify_context os/signal.NotifyContext
// notify_context returns a copy of the parent context that is marked done
// (its Done channel is closed) when one of the listed signals arrives,
// when the returned stop function is called, or when the parent context's
// Done channel is closed, whichever happens first.
// The stop function unregisters the signal behavior, which, like [signal.Reset],
// may restore the default behavior for a given signal. For example, the default
// behavior of a Go program receiving `os::interrupt` is to exit. Calling
// NotifyContext(parent, os.Interrupt) will change the behavior to cancel
// the returned context. Future interrupts received will not trigger the default
// (exit) behavior until the returned stop function is called.
// If a signal causes the returned context to be canceled, calling
// `context::cause` on it will return an error describing the signal.
// The stop function releases resources associated with it, so code should
// call stop as soon as the operations running in this Context complete and
// signals no longer need to be diverted to the context.
export function notify_context(parent: context::Context, signals: [os::Signal]...) -> (context::Context, context::CancelFunc) {
    let mutable ctx: context::Context = nil
    let mutable cancel: context::CancelCauseFunc = nil
    (ctx, cancel) = context::with_cancel_cause(parent)
    let mutable c = &SignalCtx { context: ctx, cancel: cancel, signals: signals }
    c.ch = Channel<os::Signal>::new(1)
    notify(c.ch, c.signals...)
    if ctx.err() == nil {
        concurrently { function() {
            wait race {
                let s = c.ch.receive() => {
                    c.cancel((s.string() + " signal received") as SignalError)
                }
                c.context.done().receive() => {
                }
            }
        }() }
    }
    return (c, c.stop)
}

struct SignalCtx {
    export context: context::Context,
    cancel: context::CancelCauseFunc,
    signals: [os::Signal],
    ch: Channel<os::Signal>,
}

export function (self_recv: SignalCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: SignalCtx).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: SignalCtx).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: SignalCtx).value(key: any) -> any {
    return self_recv.context.value(key)
}

function (c: &SignalCtx).stop() {
    c.cancel(nil)
    stop(c.ch)
}

interface Stringer {
    function string() -> string
}

export function (c: &SignalCtx).string() -> string {
    let mutable buf: [byte] = nil
    let mutable name = (assert_as<Stringer>(c.context)).string()
    name = name[..<name.length() - ".WithCancel".length()]
    buf = buf.extend("signal.NotifyContext(" + name)
    if c.signals.length() != 0 {
        buf = buf.extend(", [")
        for (i, s) in c.signals {
            buf = buf.extend(s.string())
            if i != c.signals.length() - 1 {
                buf = buf.appending(' ')
            }
        }
        buf = buf.appending(']')
    }
    buf = buf.appending(')')
    return buf as string
}

type SignalError = string

export function (s: SignalError).error() -> string {
    return s as string
}

export function (s: SignalError).is(target: Error) -> boolean {
    if target == context::canceled {
        return true
    }
    return false
}
