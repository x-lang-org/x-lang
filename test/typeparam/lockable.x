// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/lockable.x
module main

import sync

// A Lockable is a value that may be safely simultaneously accessed
// from multiple tasks via the Get and Set methods.
export struct Lockable<T> {
    x: T,
    mu: sync::Mutex,
}

// Get returns the value stored in a Lockable.
function (mutable l: &Lockable<T>).get() -> T {
    l.mu.lock()
    defer l.mu.unlock()
    return l.x
}

// Lockable.set sets the value in a Lockable.
function (mutable l: &Lockable<T>).set(v: T) {
    l.mu.lock()
    defer l.mu.unlock()
    l.x = v
}

function main() {
    let mutable sl = Lockable<string> { x: "a" }
    {
        let got = sl.get()
        if got != "a" {
            panic(got)
        }
    }
    sl.set("b")
    {
        let got = sl.get()
        if got != "b" {
            panic(got)
        }
    }
    let mutable il = Lockable<integer> { x: 1 }
    {
        let got = il.get()
        if got != 1 {
            panic(got)
        }
    }
    il.set(2)
    {
        let got = il.get()
        if got != 2 {
            panic(got)
        }
    }
}
