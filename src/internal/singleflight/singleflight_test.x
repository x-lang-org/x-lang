// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/singleflight/singleflight_test.go
module singleflight

import errors
import fmt
import sync
import sync.atomic
import testing
import time

export function test_do(mutable t: &testing::T) {
    let mutable g = Group {}
    let (v, err, _) = g.do("key", function() -> (any, Error) {
        return ("bar", nil)
    })
    {
        let got = fmt::sprintf("%v (%T)", v, v)
        let want = "bar (string)"
        if got != want {
            t.common.errorf("Do = %v; want %v", got, want)
        }
    }
    if err != nil {
        t.common.errorf("Do error = %v", err)
    }
}

export function test_do_err(mutable t: &testing::T) {
    let mutable g = Group {}
    let some_err = errors::new("some error")
    let (v, err, _) = g.do("key", function() -> (any, Error) {
        return (nil, some_err)
    })
    if err != some_err {
        t.common.errorf("Do error = %v; want someErr %v", err, some_err)
    }
    if v != nil {
        t.common.errorf("unexpected non-nil value %#v", v)
    }
}

export function test_do_dup_suppress(mutable t: &testing::T) {
    let mutable g = Group {}
    let mutable wg1 = sync::WaitGroup {}
    let mutable wg2 = sync::WaitGroup {}
    let c = Channel<string>::new(1)
    let mutable calls = atomic::Int32 {}
    let fn = function() -> (any, Error) {
        if calls.add(1) == 1 {
            wg1.done()
        }
        let v = c.receive()
        c.send(v)
        time::sleep(10 * time::MILLISECOND)
        return (v, nil)
    }
    const N = 10
    wg1.add(1)
    {
        let mutable i = 0
        while i < N {
            wg1.add(1)
            wg2.add(1)
            concurrently { function() {
                defer wg2.done()
                wg1.done()
                let (v, err, _) = g.do("key", fn)
                if err != nil {
                    t.common.errorf("Do error: %v", err)
                    return
                }
                {
                    let (s, _) = try_as<string>(v)
                    if s != "bar" {
                        t.common.errorf("Do = %T %v; want %q", v, v, "bar")
                    }
                }
            }() }
            i += 1
        }
    }
    wg1.wait()
    c.send("bar")
    wg2.wait()
    {
        let got = calls.load()
        if got <= 0 or got >= N {
            t.common.errorf("number of calls = %d; want over 0 and less than %d", got, N)
        }
    }
}

export function test_forget_unshared(mutable t: &testing::T) {
    let mutable g = Group {}
    let mutable first_started = sync::WaitGroup {}
    let mutable first_finished = sync::WaitGroup {}
    first_started.add(1)
    first_finished.add(1)
    let key = "key"
    let first_ch = Channel<struct {}>::new()
    concurrently { function() {
        g.do(key, function() -> (any, Error) {
            let i: any = nil
            let e: Error = nil
            first_started.done()
            first_ch.receive()
            return (i, e)
        })
        first_finished.done()
    }() }
    first_started.wait()
    g.forget_unshared(key)
    let second_ch = Channel<struct {}>::new()
    concurrently { function() {
        g.do(key, function() -> (any, Error) {
            second_ch.send(struct {})
            second_ch.receive()
            return (2, nil)
        })
    }() }
    second_ch.receive()
    let result_ch = g.do_chan(key, function() -> (any, Error) {
        panic("third must not be started")
    })
    if g.forget_unshared(key) {
        t.common.errorf("Before first goroutine finished, key %q is shared, should return false", key)
    }
    first_ch.close()
    first_finished.wait()
    if g.forget_unshared(key) {
        t.common.errorf("After first goroutine finished, key %q is still shared, should return false", key)
    }
    second_ch.send(struct {})
    {
        let result = result_ch.receive()
        if result.val != 2 {
            t.common.errorf("We should receive result produced by second call, expected: 2, got %d", result.val)
        }
    }
}

export function test_do_and_forget_unshared_race(mutable t: &testing::T) {
    t.parallel()
    let mutable g = Group {}
    let key = "key"
    let mutable d = time::MILLISECOND
    loop {
        let mutable calls = atomic::Int64 {}
        let mutable shared = atomic::Int64 {}
        const N = 1000
        let mutable wg = sync::WaitGroup {}
        wg.add(N)
        {
            let mutable i = 0
            while i < N {
                concurrently { function() {
                    g.do(key, function() -> (any, Error) {
                        time::sleep(d)
                        return (calls.add(1), nil)
                    })
                    if not g.forget_unshared(key) {
                        shared.add(1)
                    }
                    wg.done()
                }() }
                i += 1
            }
        }
        wg.wait()
        if calls.load() != 1 {
            d *= 2
            continue
        }
        if shared.load() > 0 {
            t.common.errorf("after a single shared Do, ForgetUnshared returned false %d times", shared.load())
        }
        break
    }
}
