// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for declaration and use of a parameterized embedded field.

// X 0.0.1 — test/typeparam/genembed2.x
module main

import fmt
import sync

export struct MyStruct<T> {
    val: T,
}

export struct Lockable<T> {
    export my_struct: MyStruct<T>,
    mu: sync::Mutex,
}

// Lockable.get returns the value stored in a Lockable.
export function (mutable l: &Lockable<T>).get() -> T {
    l.mu.lock()
    defer l.mu.unlock()
    return l.my_struct.val
}

// Lockable.set sets the value in a Lockable.
export function (mutable l: &Lockable<T>).set(v: T) {
    l.mu.lock()
    defer l.mu.unlock()
    l.my_struct = MyStruct<T> { val: v }
}

function main() {
    let mutable li = Lockable<integer> {}
    li.set(5)
    {
        let got = li.get()
        let want = 5
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
