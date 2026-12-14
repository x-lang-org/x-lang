// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package singleflight provides a duplicate function call suppression
// mechanism.

// Translated from go1.27.5 src/internal/singleflight/singleflight.go
module singleflight

import sync

// Call is an in-flight or completed singleflight.Do call
struct Call {
    wg: sync::WaitGroup,
    val: any,
    err: Error,
    dups: integer,
    chans: [Channel<Result>],
}

// Group represents a class of work and forms a namespace in
// which units of work can be executed with duplicate suppression.
export struct Group {
    mu: sync::Mutex,
    m: {string: &Call},
}

// Result holds the results of Do, so they can be passed
// on a channel.
export struct Result {
    export val: any,
    export err: Error,
    export shared: boolean,
}

// Group.do executes and returns the results of the given function, making
// sure that only one execution is in-flight for a given key at a
// time. If a duplicate comes in, the duplicate caller waits for the
// original to complete and receives the same results.
// The return value shared indicates whether v was given to multiple callers.
export function (mutable g: &Group).do(key: string, fn: () -> (any, Error)) -> (any, Error, boolean) {
    g.mu.lock()
    if g.m == nil {
        g.m = ({string: &Call})::new()
    }
    {
        let (mutable c, ok) = g.m[key]
        if ok {
            c.dups += 1
            g.mu.unlock()
            c.wg.wait()
            return (c.val, c.err, true)
        }
    }
    let mutable c = &Call {}
    c.wg.add(1)
    g.m[key] = c
    g.mu.unlock()
    g.do_call(c, key, fn)
    return (c.val, c.err, c.dups > 0)
}

// Group.do_chan is like Do but returns a channel that will receive the
// results when they are ready.
export function (mutable g: &Group).do_chan(key: string, fn: () -> (any, Error)) -> Channel<Result> {
    let ch = Channel<Result>::new(1)
    g.mu.lock()
    if g.m == nil {
        g.m = ({string: &Call})::new()
    }
    {
        let (mutable c, ok) = g.m[key]
        if ok {
            c.dups += 1
            c.chans = c.chans.appending(ch)
            g.mu.unlock()
            return ch
        }
    }
    let mutable c = &Call { chans: [ch] }
    c.wg.add(1)
    g.m[key] = c
    g.mu.unlock()
    concurrently { g.do_call(c, key, fn) }
    return ch
}

// Group.do_call handles the single call for a key.
function (mutable g: &Group).do_call(mutable c: &Call, key: string, fn: () -> (any, Error)) {
    (c.val, c.err) = fn()
    g.mu.lock()
    c.wg.done()
    if g.m[key] == c {
        g.m.remove(key)
    }
    for ch in c.chans {
        ch.send(Result { val: c.val, err: c.err, shared: c.dups > 0 })
    }
    g.mu.unlock()
}

// Group.forget_unshared tells the singleflight to forget about a key if it is not
// shared with any other tasks. Future calls to Do for a forgotten key
// will call the function rather than waiting for an earlier call to complete.
// Returns whether the key was forgotten or unknown--that is, whether no
// other tasks are waiting for the result.
export function (mutable g: &Group).forget_unshared(key: string) -> boolean {
    g.mu.lock()
    defer g.mu.unlock()
    let (c, ok) = g.m[key]
    if not ok {
        return true
    }
    if c.dups == 0 {
        g.m.remove(key)
        return true
    }
    return false
}
