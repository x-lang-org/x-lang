// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/once.go
module sync

import sync.atomic

// Once is an object that will perform exactly one action.
// A Once must not be copied after first use.
// In the terminology of [the Go memory model],
// the return from f “synchronizes before”
// the return from any call of once.Do(f).
// [the Go memory model]: https://go.dev/ref/mem
export struct Once {
    _no_copy: NoCopy,
    done: atomic::Bool,
    m: Mutex,
}

// Once.do calls the function f if and only if Do is being called for the
// first time for this instance of `Once`. In other words, given
// var once Once
// if once.Do(f) is called multiple times, only the first call will invoke f,
// even if f has a different value in each invocation. A new instance of
// Once is required for each function to execute.
// Do is intended for initialization that must be run exactly once. Since f
// is niladic, it may be necessary to use a function literal to capture the
// arguments to a function to be invoked by Do:
// config.once.Do(func() { config.init(filename) })
// Because no call to Do returns until the one call to f returns, if f causes
// Do to be called, it will deadlock.
// If f panics, Do considers it to have returned; future calls of Do return
// without calling f.
export function (mutable o: &Once).do(f: () -> unit) {
    if not o.done.load() {
        o.do_slow(f)
    }
}

function (mutable o: &Once).do_slow(f: () -> unit) {
    o.m.lock()
    defer o.m.unlock()
    if not o.done.load() {
        defer o.done.store(true)
        f()
    }
}
