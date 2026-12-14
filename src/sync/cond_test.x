// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/cond_test.go
module sync_test

import reflect
import runtime
import sync as .
import testing
import unsafe as _

//go:linkname test_cond_signal sync.TestCondSignal
export function test_cond_signal(mutable t: &testing::T) {
    let mutable m: Mutex = sync::Mutex {}
    let mutable c = new_cond(&m)
    let mutable n = 2
    let running = Channel<boolean>::new(n)
    let awake = Channel<boolean>::new(n)
    {
        let mutable i = 0
        while i < n {
            concurrently { function() {
                m.lock()
                running.send(true)
                c.wait()
                awake.send(true)
                m.unlock()
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < n {
            running.receive()
            i += 1
        }
    }
    while n > 0 {
        wait race {
            awake.receive() => {
                t.fatal("goroutine not asleep")
            }
            _ => {
            }
        }
        m.lock()
        c.signal()
        m.unlock()
        awake.receive()
        wait race {
            awake.receive() => {
                t.fatal("too many goroutines awake")
            }
            _ => {
            }
        }
        n -= 1
    }
    c.signal()
}

//go:linkname test_cond_signal_generations sync.TestCondSignalGenerations
export function test_cond_signal_generations(mutable t: &testing::T) {
    let mutable m: Mutex = sync::Mutex {}
    let mutable c = new_cond(&m)
    let n = 100
    let running = Channel<boolean>::new(n)
    let awake = Channel<integer>::new(n)
    {
        let mutable i = 0
        while i < n {
            concurrently { function(i: integer) {
                m.lock()
                running.send(true)
                c.wait()
                awake.send(i)
                m.unlock()
            }(i) }
            if i > 0 {
                let a = awake.receive()
                if a != i - 1 {
                    t.fatalf("wrong goroutine woke up: want %d, got %d", i - 1, a)
                }
            }
            running.receive()
            m.lock()
            c.signal()
            m.unlock()
            i += 1
        }
    }
}

//go:linkname test_cond_broadcast sync.TestCondBroadcast
export function test_cond_broadcast(mutable t: &testing::T) {
    let mutable m: Mutex = sync::Mutex {}
    let mutable c = new_cond(&m)
    let n = 200
    let running = Channel<integer>::new(n)
    let awake = Channel<integer>::new(n)
    let mutable exit = false
    {
        let mutable i = 0
        while i < n {
            concurrently { function(g: integer) {
                m.lock()
                while not exit {
                    running.send(g)
                    c.wait()
                    awake.send(g)
                }
                m.unlock()
            }(i) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < n {
            {
                let mutable i = 0
                while i < n {
                    running.receive()
                    i += 1
                }
            }
            if i == n - 1 {
                m.lock()
                exit = true
                m.unlock()
            }
            wait race {
                awake.receive() => {
                    t.fatal("goroutine not asleep")
                }
                _ => {
                }
            }
            m.lock()
            c.broadcast()
            m.unlock()
            let mutable seen = ([boolean])::with_length(n)
            {
                let mutable i = 0
                while i < n {
                    let g = awake.receive()
                    if seen[g] {
                        t.fatal("goroutine woke up twice")
                    }
                    seen[g] = true
                    i += 1
                }
            }
            i += 1
        }
    }
    wait race {
        running.receive() => {
            t.fatal("goroutine did not exit")
        }
        _ => {
        }
    }
    c.broadcast()
}

//go:linkname test_race sync.TestRace
export function test_race(mutable t: &testing::T) {
    let mutable x = 0
    let mutable c = new_cond(&Mutex {})
    let done = Channel<boolean>::new()
    concurrently { function() {
        c.l.lock()
        x = 1
        c.wait()
        if x != 2 {
            t.error("want 2")
        }
        x = 3
        c.signal()
        c.l.unlock()
        done.send(true)
    }() }
    concurrently { function() {
        c.l.lock()
        loop {
            if x == 1 {
                x = 2
                c.signal()
                break
            }
            c.l.unlock()
            runtime::gosched()
            c.l.lock()
        }
        c.l.unlock()
        done.send(true)
    }() }
    concurrently { function() {
        c.l.lock()
        loop {
            if x == 2 {
                c.wait()
                if x != 3 {
                    t.error("want 3")
                }
                break
            }
            if x == 3 {
                break
            }
            c.l.unlock()
            runtime::gosched()
            c.l.lock()
        }
        c.l.unlock()
        done.send(true)
    }() }
    done.receive()
    done.receive()
    done.receive()
}

//go:linkname test_cond_signal_stealing sync.TestCondSignalStealing
export function test_cond_signal_stealing(t: &testing::T) {
    {
        let mutable iters = 0
        while iters < 1000 {
            let mutable m: Mutex = sync::Mutex {}
            let mutable cond = new_cond(&m)
            let ch = Channel<struct {}>::new()
            concurrently { function() {
                m.lock()
                ch.send(struct {})
                cond.wait()
                m.unlock()
                ch.send(struct {})
            }() }
            ch.receive()
            m.lock()
            m.unlock()
            let mutable done = false
            concurrently { function() {
                cond.broadcast()
            }() }
            concurrently { function() {
                m.lock()
                while not done {
                    cond.wait()
                }
                m.unlock()
            }() }
            ch.receive()
            m.lock()
            done = true
            m.unlock()
            cond.broadcast()
            iters += 1
        }
    }
}

//go:linkname test_cond_copy sync.TestCondCopy
export function test_cond_copy(mutable t: &testing::T) {
    defer function() {
        let err = recover()
        if err == nil or assert_as<string>(err) != "sync.Cond is copied" {
            t.fatalf("got %v, expect sync.Cond is copied", err)
        }
    }()
    let mutable c = Cond { l: &Mutex {} }
    c.signal()
    let mutable c2: Cond = sync::Cond {}
    reflect::value_of(&c2).elem().set(reflect::value_of(&c).elem())
    c2.signal()
}

//go:linkname benchmark_cond1 sync.BenchmarkCond1
export function benchmark_cond1(b: &testing::B) {
    benchmark_cond(b, 1)
}

//go:linkname benchmark_cond2 sync.BenchmarkCond2
export function benchmark_cond2(b: &testing::B) {
    benchmark_cond(b, 2)
}

//go:linkname benchmark_cond4 sync.BenchmarkCond4
export function benchmark_cond4(b: &testing::B) {
    benchmark_cond(b, 4)
}

//go:linkname benchmark_cond8 sync.BenchmarkCond8
export function benchmark_cond8(b: &testing::B) {
    benchmark_cond(b, 8)
}

//go:linkname benchmark_cond16 sync.BenchmarkCond16
export function benchmark_cond16(b: &testing::B) {
    benchmark_cond(b, 16)
}

//go:linkname benchmark_cond32 sync.BenchmarkCond32
export function benchmark_cond32(b: &testing::B) {
    benchmark_cond(b, 32)
}

//go:linkname benchmark_cond sync.benchmarkCond
function benchmark_cond(b: &testing::B, waiters: integer) {
    let mutable c = new_cond(&Mutex {})
    let done = Channel<boolean>::new()
    let mutable id = 0
    {
        let mutable routine = 0
        while routine < waiters + 1 {
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < b.n {
                        c.l.lock()
                        if id == -1 {
                            c.l.unlock()
                            break
                        }
                        id += 1
                        if id == waiters + 1 {
                            id = 0
                            c.broadcast()
                        } else {
                            c.wait()
                        }
                        c.l.unlock()
                        i += 1
                    }
                }
                c.l.lock()
                id = -1
                c.broadcast()
                c.l.unlock()
                done.send(true)
            }() }
            routine += 1
        }
    }
    {
        let mutable routine = 0
        while routine < waiters + 1 {
            done.receive()
            routine += 1
        }
    }
}
