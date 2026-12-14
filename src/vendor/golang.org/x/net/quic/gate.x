// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/gate.go
module quic

import context

// An gate is a monitor (mutex + condition variable) with one bit of state.
// The condition may be either set or unset.
// Lock operations may be unconditional, or wait for the condition to be set.
// Unlock operations record the new state of the condition.
struct Gate {
    set: Channel<struct {}>,
    unset: Channel<struct {}>,
}

// new_gate returns a new, unlocked gate with the condition unset.
function new_gate() -> Gate {
    let mutable g = new_locked_gate()
    g.unlock(false)
    return g
}

// new_locked_gate returns a new, locked gate.
function new_locked_gate() -> Gate {
    return Gate { set: Channel<struct {}>::new(1), unset: Channel<struct {}>::new(1) }
}

// Gate.lock acquires the gate unconditionally.
// It reports whether the condition is set.
function (g: &Gate).lock() -> boolean {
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
// If the context expires, waitAndLock returns an error and does not acquire the gate.
function (g: &Gate).wait_and_lock(ctx: context::Context) -> Error {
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
function (g: &Gate).lock_if_set() -> boolean {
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
function (g: &Gate).unlock(set: boolean) {
    if set {
        g.set.send(struct {})
    } else {
        g.unset.send(struct {})
    }
}

// Gate.unlock_func sets the condition to the result of f and releases the gate.
// Useful in defers.
function (mutable g: &Gate).unlock_func(f: () -> boolean) {
    g.unlock(f())
}
