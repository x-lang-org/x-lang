// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140cache/cache_test.go
module fips140cache

import context
import errors
import runtime
import sync
import testing
import time

export function test_cache(mutable t: &testing::T) {
    let mutable c = &Cache<Key, Value> {}
    let check_true = function(_: &Value) -> boolean {
        return true
    }
    let check_false = function(_: &Value) -> boolean {
        return false
    }
    let new_not_called = function() -> (&Value, Error) {
        t.common.helper()
        t.common.fatal("new called")
        return (nil, nil)
    }
    let mutable k1 = new_key()
    let v1 = &Value {}
    let (mutable v, mutable err) = c.get(k1, function() -> (&Value, Error) {
        return (v1, nil)
    }, check_true)
    expect_value(t, v, err, v1)
    (v, err) = c.get(k1, new_not_called, check_true)
    expect_value(t, v, err, v1)
    let v2 = &Value {}
    (v, err) = c.get(k1, function() -> (&Value, Error) {
        return (v2, nil)
    }, check_false)
    expect_value(t, v, err, v2)
    (v, err) = c.get(k1, new_not_called, check_true)
    expect_value(t, v, err, v2)
    expect_map_size(t, c, 1)
    wait_unreachable(t, &k1)
    expect_map_size(t, c, 0)
    let mutable k2 = new_key()
    let err1 = errors::new("error")
    (_, err) = c.get(k2, function() -> (&Value, Error) {
        return (nil, err1)
    }, check_true)
    if err != err1 {
        t.common.errorf("got %v, want %v", err, err1)
    }
    expect_map_size(t, c, 0)
    (v, err) = c.get(k2, function() -> (&Value, Error) {
        return (v1, nil)
    }, check_true)
    expect_value(t, v, err, v1)
    (_, err) = c.get(k2, function() -> (&Value, Error) {
        return (v2, err1)
    }, check_false)
    if err != err1 {
        t.common.errorf("got %v, want %v", err, err1)
    }
    (v, err) = c.get(k2, new_not_called, check_true)
    expect_value(t, v, err, v1)
    expect_map_size(t, c, 1)
    let mutable k3 = new_key()
    (v, err) = c.get(k3, function() -> (&Value, Error) {
        return (v1, nil)
    }, check_true)
    expect_value(t, v, err, v1)
    expect_map_size(t, c, 2)
    wait_unreachable(t, &k2)
    wait_unreachable(t, &k3)
    expect_map_size(t, c, 0)
    let mutable keys = ([&Key])::with_length(100)
    for i in 0..<keys.length() {
        keys[i] = new_key()
        let v1 = &Value {}
        let v2 = &Value {}
        let start = Channel<struct {}>::new()
        let mutable wg = sync::WaitGroup {}
        wg.add(2)
        concurrently { function() {
            start.receive()
            let (v, err) = c.get(keys[i], function() -> (&Value, Error) {
                return (v1, nil)
            }, check_true)
            expect_value(t, v, err, v1, v2)
            wg.done()
        }() }
        concurrently { function() {
            start.receive()
            let (v, err) = c.get(keys[i], function() -> (&Value, Error) {
                return (v2, nil)
            }, check_true)
            expect_value(t, v, err, v1, v2)
            wg.done()
        }() }
        start.close()
        wg.wait()
        let v3 = &Value {}
        let (v, err) = c.get(keys[i], function() -> (&Value, Error) {
            return (v3, nil)
        }, check_true)
        expect_value(t, v, err, v1, v2)
    }
    for i in 0..<keys.length() {
        wait_unreachable(t, &keys[i])
    }
    expect_map_size(t, c, 0)
}

struct Key {
    _pad0: &integer,
}

struct Value {
    _pad0: &integer,
}

// new_key allocates a key value on the heap.
//go:noinline
function new_key() -> &Key {
    return &Key {}
}

function expect_value(mutable t: &testing::T, v: &Value, err: Error, want: [&Value]...) {
    t.common.helper()
    if err != nil {
        t.common.fatal(err)
    }
    for w in want {
        if v == w {
            return
        }
    }
    t.common.errorf("got %p, want %p", v, want)
}

function expect_map_size(mutable t: &testing::T, mutable c: &Cache<Key, Value>, want: integer) {
    t.common.helper()
    let mutable size: integer = 0
    for _ in 0..<10 {
        size = 0
        c.m.range(function(_: any, _: any) -> boolean {
            size += 1
            return true
        })
        if size == want {
            return
        }
        time::sleep(100 * time::MILLISECOND)
    }
    t.common.errorf("got %d, want %d", size, want)
}

function wait_unreachable(mutable t: &testing::T, mutable k: &&Key) {
    let (ctx, cancel) = context::with_cancel(t.common.context())
    defer cancel()
    runtime::add_cleanup(*k, function(_: &integer) {
        cancel()
    }, nil)
    *k = nil
    while ctx.err() == nil {
        runtime::gc()
    }
    if ctx.err() != context::canceled {
        t.common.fatal(ctx.err())
    }
}
