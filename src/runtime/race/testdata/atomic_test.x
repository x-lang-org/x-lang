// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import runtime
import sync
import sync.atomic
import testing
import unsafe

export function test_no_race_atomic_add_int64(mutable t: &testing::T) {
    let mutable x1: int8 = 0
    let mutable x2: int8 = 0
    _ = x1 + x2
    let mutable s: int64 = 0
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            x1 = 1
            if atomic::add_int64(&s, 1) == 2 {
                x2 = 1
            }
            ch.send(true)
        }() }
    concurrently { function() {
            x2 = 1
            if atomic::add_int64(&s, 1) == 2 {
                x1 = 1
            }
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_race_atomic_add_int64(mutable t: &testing::T) {
    let mutable x1: int8 = 0
    let mutable x2: int8 = 0
    _ = x1 + x2
    let mutable s: int64 = 0
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            x1 = 1
            if atomic::add_int64(&s, 1) == 1 {
                x2 = 1
            }
            ch.send(true)
        }() }
    concurrently { function() {
            x2 = 1
            if atomic::add_int64(&s, 1) == 1 {
                x1 = 1
            }
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_no_race_atomic_add_int32(mutable t: &testing::T) {
    let mutable x1: int8 = 0
    let mutable x2: int8 = 0
    _ = x1 + x2
    let mutable s: int32 = 0
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            x1 = 1
            if atomic::add_int32(&s, 1) == 2 {
                x2 = 1
            }
            ch.send(true)
        }() }
    concurrently { function() {
            x2 = 1
            if atomic::add_int32(&s, 1) == 2 {
                x1 = 1
            }
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_no_race_atomic_load_add_int32(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: int32 = 0
    concurrently { function() {
            x = 2
            atomic::add_int32(&s, 1)
        }() }
    while atomic::load_int32(&s) != 1 {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_load_store_int32(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: int32 = 0
    concurrently { function() {
            x = 2
            atomic::store_int32(&s, 1)
        }() }
    while atomic::load_int32(&s) != 1 {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_store_cas_int32(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: int32 = 0
    concurrently { function() {
            x = 2
            atomic::store_int32(&s, 1)
        }() }
    while not atomic::compare_and_swap_int32(&s, 1, 0) {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_cas_load_int32(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: int32 = 0
    concurrently { function() {
            x = 2
            if not atomic::compare_and_swap_int32(&s, 0, 1) {
                panic("")
            }
        }() }
    while atomic::load_int32(&s) != 1 {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_cascas_int32(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: int32 = 0
    concurrently { function() {
            x = 2
            if not atomic::compare_and_swap_int32(&s, 0, 1) {
                panic("")
            }
        }() }
    while not atomic::compare_and_swap_int32(&s, 1, 0) {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_cascas_int32_2(mutable t: &testing::T) {
    let mutable x1: int8 = 0
    let mutable x2: int8 = 0
    _ = x1 + x2
    let mutable s: int32 = 0
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            x1 = 1
            if not atomic::compare_and_swap_int32(&s, 0, 1) {
                x2 = 1
            }
            ch.send(true)
        }() }
    concurrently { function() {
            x2 = 1
            if not atomic::compare_and_swap_int32(&s, 0, 1) {
                x1 = 1
            }
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_no_race_atomic_load_int64(mutable t: &testing::T) {
    let mutable x: int32 = 0
    _ = x
    let mutable s: int64 = 0
    concurrently { function() {
            x = 2
            atomic::add_int64(&s, 1)
        }() }
    while atomic::load_int64(&s) != 1 {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_cascasu_int64(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: uint64 = 0
    concurrently { function() {
            x = 2
            if not atomic::compare_and_swap_uint64(&s, 0, 1) {
                panic("")
            }
        }() }
    while not atomic::compare_and_swap_uint64(&s, 1, 0) {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_load_store_pointer(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: unsafe::Pointer = nil
    let mutable y: integer = 2
    let mutable p: unsafe::Pointer = ((&y) as unsafe::Pointer)
    concurrently { function() {
            x = 2
            atomic::store_pointer(&s, p)
        }() }
    while atomic::load_pointer(&s) != p {
        runtime::gosched()
    }
    x = 1
}

export function test_no_race_atomic_store_cas_uint64(mutable t: &testing::T) {
    let mutable x: int64 = 0
    _ = x
    let mutable s: uint64 = 0
    concurrently { function() {
            x = 2
            atomic::store_uint64(&s, 1)
        }() }
    while not atomic::compare_and_swap_uint64(&s, 1, 0) {
        runtime::gosched()
    }
    x = 1
}

export function test_race_atomic_store_load(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    let mutable a: uint64 = 0
    concurrently { function() {
            atomic::store_uint64(&a, 1)
            c.send(true)
        }() }
    _ = a
    c.receive()
}

export function test_race_atomic_load_store(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    let mutable a: uint64 = 0
    concurrently { function() {
            _ = atomic::load_uint64(&a)
            c.send(true)
        }() }
    a = 1
    c.receive()
}

export function test_race_atomic_add_load(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    let mutable a: uint64 = 0
    concurrently { function() {
            atomic::add_uint64(&a, 1)
            c.send(true)
        }() }
    _ = a
    c.receive()
}

export function test_race_atomic_add_store(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    let mutable a: uint64 = 0
    concurrently { function() {
            atomic::add_uint64(&a, 1)
            c.send(true)
        }() }
    a = 42
    c.receive()
}

// A nil pointer in an atomic operation should not deadlock
// the rest of the program. Used to hang indefinitely.
export function test_no_race_atomic_crash(mutable t: &testing::T) {
    let mutable mutex: sync::Mutex = sync::Mutex {}
    let mutable nilptr: &int32 = nil
    let mutable panics = 0
    defer function() {
        {
            let mutable x = recover()
            if x != nil {
                mutex.lock()
                panics += 1
                mutex.unlock()
            } else {
                panic("no panic")
            }
        }
    }()
    atomic::add_int32(nilptr, 1)
}

export function test_no_race_defer_atomic_store(mutable t: &testing::T) {
    struct Foo {
        bar: int64,
    }
    let mutable do_fork: (f: &Foo, depth: integer) -> unit = nil
    do_fork = function(mutable f: &Foo, mutable depth: integer) {
        atomic::store_int64(&f.bar, 1)
        defer atomic::store_int64(&f.bar, 0)
        if depth > 0 {
            {
                let mutable i = 0
                while i < 2 {
                    let mutable f2 = &Foo {}
                    concurrently { do_fork(f2, depth - 1) }
                    i += 1
                }
            }
        }
        runtime::gc()
    }
    let mutable f_1 = &Foo {}
    do_fork(f_1, 11)
}
