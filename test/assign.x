// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify simple assignment errors are caught by the compiler.
// Does not compile.

// X 0.0.1 — test/assign.x
module main

import sync
import time

export struct T {
    int: integer,
    export mutex: sync::Mutex,
}

export function (self_recv: &T).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &T).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &T).unlock() {
    self_recv.mutex.unlock()
}

function main() {
    {
        let mutable x = sync::Mutex {}
        let y = sync::Mutex {}
        x = y
        _ = x
    }
    {
        let mutable x = T {}
        let y = T {}
        x = y
        _ = x
    }
    {
        let mutable x: [sync::Mutex; 2] = ([sync::Mutex; 2])::zero()
        let y: [sync::Mutex; 2] = ([sync::Mutex; 2])::zero()
        x = y
        _ = x
    }
    {
        let mutable x: [T; 2] = ([T; 2])::zero()
        let y: [T; 2] = ([T; 2])::zero()
        x = y
        _ = x
    }
    {
        let x = time::Time { wall: 0, ext: 0, loc: nil }
        _ = x
    }
    {
        let x = sync::Mutex { key: 0 }
        _ = x
    }
    {
        let mutable x = &sync::Mutex {}
        let mutable y = sync::Mutex {}
        y = *x
        *x = y
        _ = x
        _ = y
    }
    {
        let x = 1
        {
            let mutable x: integer = 0
            (x, x) = (2, 3)
            _ = x
        }
        _ = x
    }
    {
        let mutable a: integer = 0
        (a, a) = (1, 2)
        _ = a
    }
}
