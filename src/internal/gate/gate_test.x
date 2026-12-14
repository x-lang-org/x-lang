// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/gate/gate_test.go
module gate_test

import context
import internal.gate
import testing
import time

export function test_gate_lock_and_unlock(mutable t: &testing::T) {
    let mutable g = gate::new(false)
    {
        let set = g.lock()
        if set {
            t.common.errorf("g.Lock of never-locked gate: true, want false")
        }
    }
    let unlockedc = Channel<struct {}>::new()
    let donec = Channel<struct {}>::new()
    concurrently { function() {
        defer donec.close()
        {
            let set = g.lock()
            if not set {
                t.common.errorf("g.Lock of set gate: false, want true")
            }
        }
        wait race {
            unlockedc.receive() => {
            }
            _ => {
                t.common.errorf("g.Lock succeeded while gate was held")
            }
        }
        g.unlock(false)
    }() }
    time::sleep(1 * time::MILLISECOND)
    unlockedc.close()
    g.unlock(true)
    donec.receive()
    {
        let set = g.lock()
        if set {
            t.common.errorf("g.Lock of unset gate: true, want false")
        }
    }
}

export function test_gate_wait_and_lock(mutable t: &testing::T) {
    let mutable g = gate::new(false)
    let (ctx, cancel) = context::with_timeout(context::background(), 1 * time::MILLISECOND)
    defer cancel()
    {
        let err = g.wait_and_lock(ctx)
        if err != context::deadline_exceeded {
            t.common.fatalf("g.WaitAndLock = %v, want context.DeadlineExceeded", err)
        }
    }
    let mutable set = false
    concurrently { function() {
        time::sleep(1 * time::MILLISECOND)
        g.lock()
        set = true
        g.unlock(true)
    }() }
    {
        let err = g.wait_and_lock(context::background())
        if err != nil {
            t.common.fatalf("g.WaitAndLock = %v, want nil", err)
        }
    }
    if not set {
        t.common.fatalf("g.WaitAndLock returned before gate was set")
    }
    g.unlock(true)
    {
        let err = g.wait_and_lock(ctx)
        if err != nil {
            t.common.fatalf("g.WaitAndLock = %v, want nil", err)
        }
    }
}

export function test_gate_lock_if_set(mutable t: &testing::T) {
    let mutable g = gate::new(false)
    {
        let locked = g.lock_if_set()
        if locked {
            t.common.fatalf("g.LockIfSet of unset gate = %v, want false", locked)
        }
    }
    g.lock()
    {
        let locked = g.lock_if_set()
        if locked {
            t.common.fatalf("g.LockIfSet of locked gate = %v, want false", locked)
        }
    }
    g.unlock(true)
    {
        let locked = g.lock_if_set()
        if not locked {
            t.common.fatalf("g.LockIfSet of set gate = %v, want true", locked)
        }
    }
}
