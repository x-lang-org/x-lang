// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/closemu.go
module sql

import sync
import sync.atomic

// A closingMutex is an RWMutex for synchronizing close.
// Unlike a sync.RWMutex, RLock takes priority over Lock.
// Reads can starve out close, but reads are safely reentrant.
struct ClosingMutex {
    state: atomic::Int64,
    mu: sync::Mutex,
    read: &sync::Cond,
    write: &sync::Cond,
}

export function (mutable m: &ClosingMutex).r_lock() {
    if m.try_r_lock() {
        return
    }
    m.mu.lock()
    defer m.mu.unlock()
    loop {
        if m.try_r_lock() {
            return
        }
        m.init()
        m.read.wait()
    }
}

export function (mutable m: &ClosingMutex).r_unlock() {
    loop {
        let x = m.state.load()
        if x < 2 {
            panic("runlock of un-rlocked mutex")
        }
        if m.state.compare_and_swap(x, x - 2) {
            if x - 2 == 1 {
                m.mu.lock()
                defer m.mu.unlock()
                m.write.broadcast()
            }
            return
        }
    }
}

export function (mutable m: &ClosingMutex).lock() {
    m.mu.lock()
    defer m.mu.unlock()
    loop {
        let x = m.state.load()
        if x == 0 or x == 1 {
            if m.state.compare_and_swap(x, -1) {
                return
            }
            continue
        }
        if x & 1 == 0 and not m.state.compare_and_swap(x, x | 1) {
            continue
        }
        m.init()
        m.write.wait()
    }
}

export function (mutable m: &ClosingMutex).unlock() {
    m.mu.lock()
    defer m.mu.unlock()
    if not m.state.compare_and_swap(-1, 0) {
        panic("unlock of unlocked mutex")
    }
    if m.read != nil {
        m.read.broadcast()
        m.write.broadcast()
    }
}

export function (mutable m: &ClosingMutex).try_r_lock() -> boolean {
    loop {
        let x = m.state.load()
        if x < 0 or x == 1 {
            return false
        }
        if m.state.compare_and_swap(x, x + 2) {
            return true
        }
    }
}

function (mutable m: &ClosingMutex).init() {
    if m.read == nil {
        m.read = sync::new_cond(&m.mu)
        m.write = sync::new_cond(&m.mu)
    }
}
