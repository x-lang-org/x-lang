// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import runtime
import sync
import testing
import time

export function test_no_race_wait_group(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable n = 1
    {
        let mutable i = 0
        while i < n {
            wg.add(1)
            let mutable j = i
            concurrently { function() {
                    x = j
                    wg.done()
                }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_race_wait_group(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable n = 2
    {
        let mutable i = 0
        while i < n {
            wg.add(1)
            let mutable j = i
            concurrently { function() {
                    x = j
                    wg.done()
                }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_no_race_wait_group2(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
            x = 1
            wg.done()
        }() }
    wg.wait()
    x = 2
}

// incrementing counter in Add and locking wg's mutex
export function test_race_wait_group_as_mutex(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable c = Channel<boolean>::new(2)
    concurrently { function() {
            wg.wait()
            time::sleep(100 * time::MILLISECOND)
            wg.add(+1)
            x = 1
            wg.add(-1)
            c.send(true)
        }() }
    concurrently { function() {
            wg.wait()
            time::sleep(100 * time::MILLISECOND)
            wg.add(+1)
            x = 2
            wg.add(-1)
            c.send(true)
        }() }
    c.receive()
    c.receive()
}

// Incorrect usage: Add is too late.
export function test_race_wait_group_wrong_wait(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(2)
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    concurrently { function() {
            wg.add(1)
            runtime::gosched()
            x = 1
            wg.done()
            c.send(true)
        }() }
    concurrently { function() {
            wg.add(1)
            runtime::gosched()
            x = 2
            wg.done()
            c.send(true)
        }() }
    wg.wait()
    c.receive()
    c.receive()
}

export function test_race_wait_group_wrong_add(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(2)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    concurrently { function() {
            wg.add(1)
            time::sleep(100 * time::MILLISECOND)
            wg.done()
            c.send(true)
        }() }
    concurrently { function() {
            wg.add(1)
            time::sleep(100 * time::MILLISECOND)
            wg.done()
            c.send(true)
        }() }
    time::sleep(50 * time::MILLISECOND)
    wg.wait()
    c.receive()
    c.receive()
}

export function test_no_race_wait_group_multiple_wait(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(2)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    concurrently { function() {
            wg.wait()
            c.send(true)
        }() }
    concurrently { function() {
            wg.wait()
            c.send(true)
        }() }
    wg.wait()
    c.receive()
    c.receive()
}

export function test_no_race_wait_group_multiple_wait2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(2)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(2)
    concurrently { function() {
            wg.done()
            wg.wait()
            c.send(true)
        }() }
    concurrently { function() {
            wg.done()
            wg.wait()
            c.send(true)
        }() }
    wg.wait()
    c.receive()
    c.receive()
}

export function test_no_race_wait_group_multiple_wait3(mutable t: &testing::T) {
    const P = 3
    let mutable data: [integer; P] = ([integer; P])::zero()
    let mutable done = Channel<boolean>::new(P)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(P)
    {
        let mutable p = 0
        while p < P {
            concurrently { function(mutable p_1: integer) {
                    data[p_1] = 42
                    wg.done()
                }(p) }
            p += 1
        }
    }
    {
        let mutable p_2 = 0
        while p_2 < P {
            concurrently { function() {
                    wg.wait()
                    {
                        let mutable p1 = 0
                        while p1 < P {
                            _ = data[p1]
                            p1 += 1
                        }
                    }
                    done.send(true)
                }() }
            p_2 += 1
        }
    }
    {
        let mutable p_3 = 0
        while p_3 < P {
            done.receive()
            p_3 += 1
        }
    }
}

// Correct usage but still a race
export function test_race_wait_group2(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(2)
    concurrently { function() {
            x = 1
            wg.done()
        }() }
    concurrently { function() {
            x = 2
            wg.done()
        }() }
    wg.wait()
}

export function test_no_race_wait_group_panic_recover(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    defer function() {
        let mutable err = recover()
        if err != "sync: negative WaitGroup counter" {
            t.fatalf("Unexpected panic: %#v", err)
        }
        x = 2
    }()
    x = 1
    wg.add(-1)
}

// TODO: this is actually a panic-synchronization test, not a
// WaitGroup test. Move it to another *_test file
// Is it possible to get a race by synchronization via panic?
export function test_no_race_wait_group_panic_recover2(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable ch = Channel<boolean>::new(1)
    let mutable f: () -> unit = function() {
        x = 2
        ch.send(true)
    }
    concurrently { function() {
            defer function() {
                let mutable err = recover()
                if err != "sync: negative WaitGroup counter" {
                }
                concurrently { f() }
            }()
            x = 1
            wg.add(-1)
        }() }
    ch.receive()
}

export function test_no_race_wait_group_transitive(mutable t: &testing::T) {
    let (mutable x, mutable y) = (0, 0)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(2)
    concurrently { function() {
            x = 42
            wg.done()
        }() }
    concurrently { function() {
            time::sleep(1e7)
            y = 42
            wg.done()
        }() }
    wg.wait()
    _ = x
    _ = y
}

export function test_no_race_wait_group_reuse(mutable t: &testing::T) {
    const P = 3
    let mutable data: [integer; P] = ([integer; P])::zero()
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable try = 0
        while try < 3 {
            wg.add(P)
            {
                let mutable p = 0
                while p < P {
                    concurrently { function(mutable p_1: integer) {
                            data[p_1] += 1
                            wg.done()
                        }(p) }
                    p += 1
                }
            }
            wg.wait()
            {
                let mutable p_2 = 0
                while p_2 < P {
                    data[p_2] += 1
                    p_2 += 1
                }
            }
            try += 1
        }
    }
}

export function test_no_race_wait_group_reuse2(mutable t: &testing::T) {
    const P = 3
    let mutable data: [integer; P] = ([integer; P])::zero()
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable try = 0
        while try < 3 {
            wg.add(P)
            {
                let mutable p = 0
                while p < P {
                    concurrently { function(mutable p_1: integer) {
                            data[p_1] += 1
                            wg.done()
                        }(p) }
                    p += 1
                }
            }
            let mutable done = Channel<boolean>::new()
            concurrently { function() {
                    wg.wait()
                    {
                        let mutable p_2 = 0
                        while p_2 < P {
                            data[p_2] += 1
                            p_2 += 1
                        }
                    }
                    done.send(true)
                }() }
            wg.wait()
            done.receive()
            {
                let mutable p_3 = 0
                while p_3 < P {
                    data[p_3] += 1
                    p_3 += 1
                }
            }
            try += 1
        }
    }
}

export function test_race_wait_group_reuse(mutable t: &testing::T) {
    const P = 3
    const T = 3
    let mutable done = Channel<boolean>::new(T)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable try = 0
        while try < T {
            let mutable data: [integer; P] = ([integer; P])::zero()
            wg.add(P)
            {
                let mutable p = 0
                while p < P {
                    concurrently { function(mutable p_1: integer) {
                            time::sleep(50 * time::MILLISECOND)
                            data[p_1] += 1
                            wg.done()
                        }(p) }
                    p += 1
                }
            }
            concurrently { function() {
                    wg.wait()
                    {
                        let mutable p_2 = 0
                        while p_2 < P {
                            data[p_2] += 1
                            p_2 += 1
                        }
                    }
                    done.send(true)
                }() }
            time::sleep(100 * time::MILLISECOND)
            wg.wait()
            try += 1
        }
    }
    {
        let mutable try_1 = 0
        while try_1 < T {
            done.receive()
            try_1 += 1
        }
    }
}

export function test_no_race_wait_group_concurrent_add(mutable t: &testing::T) {
    const P = 4
    let mutable waiting = Channel<boolean>::new(P)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable p = 0
        while p < P {
            concurrently { function() {
                    wg.add(1)
                    waiting.send(true)
                    wg.done()
                }() }
            p += 1
        }
    }
    {
        let mutable p_1 = 0
        while p_1 < P {
            waiting.receive()
            p_1 += 1
        }
    }
    wg.wait()
}
