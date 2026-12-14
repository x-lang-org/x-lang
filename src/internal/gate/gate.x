// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gate contains an alternative condition variable.

// Translated from go1.27.5 src/internal/gate/gate.go
module gate

import context

// A Gate is a monitor (mutex + condition variable) with one bit of state.
// The condition may be either set or unset.
// Lock operations may be unconditional, or wait for the condition to be set.
// Unlock operations record the new state of the condition.
export struct Gate {
    set: Channel<struct {}>,
    unset: Channel<struct {}>,
}

// new returns a new, unlocked gate.
export function new(set: boolean) -> Gate {
    let mutable g = Gate { set: Channel<struct {}>::new(1), unset: Channel<struct {}>::new(1) }
    g.unlock(set)
    return g
}

// Gate.lock acquires the gate unconditionally.
// It reports whether the condition is set.
export function (g: &Gate).lock() -> boolean {
    wait race {
        g.set.receive() => {
            return true
        }
        g.unset.receive() => {
            return false
        }
    }
}

// Gate.wait_and_lock waits until the condition is set before acquiring the gate.
// If the context expires, WaitAndLock returns an error and does not acquire the gate.
export function (g: &Gate).wait_and_lock(ctx: context::Context) -> Error {
    wait race {
        g.set.receive() => {
            return nil
        }
        _ => {
        }
    }
    wait race {
        g.set.receive() => {
            return nil
        }
        ctx.done().receive() => {
            return ctx.err()
        }
    }
}

// Gate.lock_if_set acquires the gate if and only if the condition is set.
export function (g: &Gate).lock_if_set() -> boolean {
    wait race {
        g.set.receive() => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Gate.unlock sets the condition and releases the gate.
export function (g: &Gate).unlock(set: boolean) {
    if set {
        g.set.send(struct {})
    } else {
        g.unset.send(struct {})
    }
}
