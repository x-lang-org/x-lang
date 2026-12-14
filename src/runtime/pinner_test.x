// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pinner_test.go
module runtime_test

import runtime
import testing
import time
import unsafe

struct Obj {
    x: int64,
    y: int64,
    z: int64,
}

struct ObjWith<T> {
    x: int64,
    y: int64,
    z: int64,
    o: T,
}

let mutable global_uintptr: uintptr = 0

let global_ptr_to_obj = &Obj {}

let global_ptr_to_obj_with_ptr = &ObjWith<&uintptr> {}

let global_ptr_to_runtime_obj = function() -> &Obj {
    return &Obj {}
}()

let global_ptr_to_runtime_obj_with_ptr = function() -> &ObjWith<&uintptr> {
    return &ObjWith<&uintptr> {}
}()

function assert_did_panic(mutable t: &testing::T) {
    if recover() == nil {
        t.common.fatal("did not panic")
    }
}

function assert_cgo_check_panics(mutable t: &testing::T, p: any) {
    defer function() {
        if recover() == nil {
            t.common.fatal("cgoCheckPointer() did not panic, make sure the tests run with cgocheck=1")
        }
    }()
    runtime::cgo_check_pointer(p, true)
}

export function test_pinner_simple(mutable t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    let p = &Obj {}
    let addr = p as unsafe::Pointer
    if runtime::is_pinned(addr) {
        t.common.fatal("already marked as pinned")
    }
    pinner.pin(p)
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
    if runtime::get_pin_counter(addr) != nil {
        t.common.fatal("pin counter should not exist")
    }
    pinner.unpin()
    if runtime::is_pinned(addr) {
        t.common.fatal("still marked as pinned")
    }
}

export function test_pinner_pin_keeps_alive_and_releases(mutable t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    let mutable p = &Obj {}
    let done = Channel<struct {}>::new()
    runtime::set_finalizer(p, function(_: any) {
        done.send(struct {})
    })
    pinner.pin(p)
    p = nil
    runtime::gc()
    runtime::gc()
    wait race {
        done.receive() => {
            t.common.fatal("Pin() didn't keep object alive")
        }
        time::after(time::MILLISECOND * 10).receive() => {
            break
        }
    }
    pinner.unpin()
    runtime::gc()
    runtime::gc()
    wait race {
        done.receive() => {
            break
        }
        time::after(time::SECOND).receive() => {
            t.common.fatal("Unpin() didn't release object")
        }
    }
}

export function test_pinner_multiple_pins_same(mutable t: &testing::T) {
    const N = 100
    let mutable pinner = runtime::Pinner {}
    let p = &Obj {}
    let addr = p as unsafe::Pointer
    if runtime::is_pinned(addr) {
        t.common.fatal("already marked as pinned")
    }
    {
        let mutable i = 0
        while i < N {
            pinner.pin(p)
            i += 1
        }
    }
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
    {
        let cnt = runtime::get_pin_counter(addr)
        if cnt == nil or *cnt != N - 1 {
            t.common.fatalf("pin counter incorrect: %d", *cnt)
        }
    }
    pinner.unpin()
    if runtime::is_pinned(addr) {
        t.common.fatal("still marked as pinned")
    }
    if runtime::get_pin_counter(addr) != nil {
        t.common.fatal("pin counter was not deleted")
    }
}

export function test_pinner_two_pinner(mutable t: &testing::T) {
    let mutable pinner1 = runtime::Pinner {}
    let mutable pinner2 = runtime::Pinner {}
    let p = &Obj {}
    let addr = p as unsafe::Pointer
    if runtime::is_pinned(addr) {
        t.common.fatal("already marked as pinned")
    }
    pinner1.pin(p)
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
    if runtime::get_pin_counter(addr) != nil {
        t.common.fatal("pin counter should not exist")
    }
    pinner2.pin(p)
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
    {
        let cnt = runtime::get_pin_counter(addr)
        if cnt == nil or *cnt != 1 {
            t.common.fatalf("pin counter incorrect: %d", *cnt)
        }
    }
    pinner1.unpin()
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
    if runtime::get_pin_counter(addr) != nil {
        t.common.fatal("pin counter should not exist")
    }
    pinner2.unpin()
    if runtime::is_pinned(addr) {
        t.common.fatal("still marked as pinned")
    }
    if runtime::get_pin_counter(addr) != nil {
        t.common.fatal("pin counter was not deleted")
    }
}

export function test_pinner_pin_zerosize_obj(mutable t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let p = &struct {}
    pinner.pin(p)
    if not runtime::is_pinned(p as unsafe::Pointer) {
        t.common.fatal("not marked as pinned")
    }
}

export function test_pinner_pin_global_ptr(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    pinner.pin(global_ptr_to_obj)
    pinner.pin(global_ptr_to_obj_with_ptr)
    pinner.pin(global_ptr_to_runtime_obj)
    pinner.pin(global_ptr_to_runtime_obj_with_ptr)
}

export function test_pinner_pin_tiny_obj(mutable t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    const N = 64
    let mutable addr: [unsafe::Pointer; 64] = ([unsafe::Pointer; 64])::zero()
    {
        let mutable i = 0
        while i < N {
            let p = &boolean::zero()
            addr[i] = p as unsafe::Pointer
            pinner.pin(p)
            pinner.pin(p)
            if not runtime::is_pinned(addr[i]) {
                t.common.fatalf("not marked as pinned: %d", i)
            }
            {
                let cnt = runtime::get_pin_counter(addr[i])
                if cnt == nil or *cnt == 0 {
                    t.common.fatalf("pin counter incorrect: %d, %d", *cnt, i)
                }
            }
            i += 1
        }
    }
    pinner.unpin()
    {
        let mutable i = 0
        while i < N {
            if runtime::is_pinned(addr[i]) {
                t.common.fatal("still marked as pinned")
            }
            if runtime::get_pin_counter(addr[i]) != nil {
                t.common.fatal("pin counter should not exist")
            }
            i += 1
        }
    }
}

export function test_pinner_interface(mutable t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    let o = &Obj {}
    let mutable ifc = o as any
    pinner.pin(&ifc)
    if not runtime::is_pinned((&ifc) as unsafe::Pointer) {
        t.common.fatal("not marked as pinned")
    }
    if runtime::is_pinned(o as unsafe::Pointer) {
        t.common.fatal("marked as pinned")
    }
    pinner.unpin()
    pinner.pin(ifc)
    if not runtime::is_pinned(o as unsafe::Pointer) {
        t.common.fatal("not marked as pinned")
    }
    if runtime::is_pinned((&ifc) as unsafe::Pointer) {
        t.common.fatal("marked as pinned")
    }
    pinner.unpin()
}

export function test_pinner_pin_non_ptr_panics(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let i: integer = 0
    defer assert_did_panic(t)
    pinner.pin(i)
}

export function test_pinner_reuse(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    let mutable p = &Obj {}
    let p2 = &p
    assert_cgo_check_panics(t, p2)
    pinner.pin(p)
    runtime::cgo_check_pointer(p2, true)
    pinner.unpin()
    assert_cgo_check_panics(t, p2)
    pinner.pin(p)
    runtime::cgo_check_pointer(p2, true)
    pinner.unpin()
}

export function test_pinner_empty_unpin(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    pinner.unpin()
    pinner.unpin()
}

export function test_pinner_leak_panics(mutable t: &testing::T) {
    let old = runtime::get_pinner_leak_panic()
    function() {
        defer assert_did_panic(t)
        old()
    }()
    let done = Channel<struct {}>::new()
    runtime::set_pinner_leak_panic(function() {
        done.send(struct {})
    })
    function() {
        let mutable pinner = runtime::Pinner {}
        let p = &Obj {}
        pinner.pin(p)
    }()
    runtime::gc()
    runtime::gc()
    wait race {
        done.receive() => {
            break
        }
        time::after(time::SECOND).receive() => {
            t.common.fatal("leak didn't make GC to panic")
        }
    }
    runtime::set_pinner_leak_panic(old)
}

export function test_pinner_cgo_check_ptr2_ptr(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let p = &Obj {}
    let p2 = &ObjWith<&Obj> { o: p }
    assert_cgo_check_panics(t, p2)
    pinner.pin(p)
    runtime::cgo_check_pointer(p2, true)
}

export function test_pinner_cgo_check_ptr2_unsafe_ptr(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let p = (&Obj {}) as unsafe::Pointer
    let p2 = &ObjWith<unsafe::Pointer> { o: p }
    assert_cgo_check_panics(t, p2)
    pinner.pin(p)
    runtime::cgo_check_pointer(p2, true)
}

export function test_pinner_cgo_check_ptr2_unknown_ptr(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let mutable p = (&Obj {}) as unsafe::Pointer
    let p2 = &p
    function() {
        defer assert_did_panic(t)
        runtime::cgo_check_pointer(p2, nil)
    }()
    pinner.pin(p)
    runtime::cgo_check_pointer(p2, nil)
}

export function test_pinner_cgo_check_interface(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let mutable ifc: any = nil
    let mutable o = Obj {}
    ifc = &o
    let p = &ifc
    assert_cgo_check_panics(t, p)
    pinner.pin(&o)
    runtime::cgo_check_pointer(p, true)
}

export function test_pinner_cgo_check_slice(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let mutable sl = [1, 2, 3]
    assert_cgo_check_panics(t, &sl)
    pinner.pin(&sl[0])
    runtime::cgo_check_pointer(&sl, true)
}

export function test_pinner_cgo_check_string(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let mutable b = "foobar" as [byte]
    let mutable str = unsafe::string(&b[0], 6)
    assert_cgo_check_panics(t, &str)
    pinner.pin(&b[0])
    runtime::cgo_check_pointer(&str, true)
}

export function test_pinner_cgo_check_pinned2_unpinned_panics(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let p = &Obj {}
    let p2 = &ObjWith<&Obj> { o: p }
    assert_cgo_check_panics(t, p2)
    pinner.pin(p2)
    assert_cgo_check_panics(t, p2)
}

export function test_pinner_cgo_check_ptr2_pinned2_unpinned(t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    defer pinner.unpin()
    let p = &Obj {}
    let p2 = &ObjWith<&Obj> { o: p }
    let p3 = &ObjWith<&ObjWith<&Obj>> { o: p2 }
    assert_cgo_check_panics(t, p2)
    assert_cgo_check_panics(t, p3)
    pinner.pin(p2)
    assert_cgo_check_panics(t, p2)
    assert_cgo_check_panics(t, p3)
    pinner.pin(p)
    runtime::cgo_check_pointer(p2, true)
    runtime::cgo_check_pointer(p3, true)
}

export function benchmark_pinner_pin_unpin_batch(mutable b: &testing::B) {
    const BATCH = 1000
    let mutable data: [&Obj; 1000] = ([&Obj; 1000])::zero()
    {
        let mutable i = 0
        while i < BATCH {
            data[i] = &Obj {}
            i += 1
        }
    }
    b.reset_timer()
    {
        let mutable n = 0
        while n < b.n {
            let mutable pinner = runtime::Pinner {}
            {
                let mutable i = 0
                while i < BATCH {
                    pinner.pin(data[i])
                    i += 1
                }
            }
            pinner.unpin()
            n += 1
        }
    }
}

export function benchmark_pinner_pin_unpin_batch_double(mutable b: &testing::B) {
    const BATCH = 1000
    let mutable data: [&Obj; 1000] = ([&Obj; 1000])::zero()
    {
        let mutable i = 0
        while i < BATCH {
            data[i] = &Obj {}
            i += 1
        }
    }
    b.reset_timer()
    {
        let mutable n = 0
        while n < b.n {
            let mutable pinner = runtime::Pinner {}
            {
                let mutable i = 0
                while i < BATCH {
                    pinner.pin(data[i])
                    pinner.pin(data[i])
                    i += 1
                }
            }
            pinner.unpin()
            n += 1
        }
    }
}

export function benchmark_pinner_pin_unpin_batch_tiny(mutable b: &testing::B) {
    const BATCH = 1000
    let mutable data: [&boolean; 1000] = ([&boolean; 1000])::zero()
    {
        let mutable i = 0
        while i < BATCH {
            data[i] = &boolean::zero()
            i += 1
        }
    }
    b.reset_timer()
    {
        let mutable n = 0
        while n < b.n {
            let mutable pinner = runtime::Pinner {}
            {
                let mutable i = 0
                while i < BATCH {
                    pinner.pin(data[i])
                    i += 1
                }
            }
            pinner.unpin()
            n += 1
        }
    }
}

export function benchmark_pinner_pin_unpin(b: &testing::B) {
    let p = &Obj {}
    {
        let mutable n = 0
        while n < b.n {
            let mutable pinner = runtime::Pinner {}
            pinner.pin(p)
            pinner.unpin()
            n += 1
        }
    }
}

export function benchmark_pinner_pin_unpin_tiny(b: &testing::B) {
    let p = &boolean::zero()
    {
        let mutable n = 0
        while n < b.n {
            let mutable pinner = runtime::Pinner {}
            pinner.pin(p)
            pinner.unpin()
            n += 1
        }
    }
}

export function benchmark_pinner_pin_unpin_double(b: &testing::B) {
    let p = &Obj {}
    {
        let mutable n = 0
        while n < b.n {
            let mutable pinner = runtime::Pinner {}
            pinner.pin(p)
            pinner.pin(p)
            pinner.unpin()
            n += 1
        }
    }
}

export function benchmark_pinner_pin_unpin_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        let p = &Obj {}
        while pb.next() {
            let mutable pinner = runtime::Pinner {}
            pinner.pin(p)
            pinner.unpin()
        }
    })
}

export function benchmark_pinner_pin_unpin_parallel_tiny(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        let p = &boolean::zero()
        while pb.next() {
            let mutable pinner = runtime::Pinner {}
            pinner.pin(p)
            pinner.unpin()
        }
    })
}

export function benchmark_pinner_pin_unpin_parallel_double(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        let p = &Obj {}
        while pb.next() {
            let mutable pinner = runtime::Pinner {}
            pinner.pin(p)
            pinner.pin(p)
            pinner.unpin()
        }
    })
}

export function benchmark_pinner_is_pinned_on_pinned(mutable b: &testing::B) {
    let mutable pinner = runtime::Pinner {}
    let ptr = &Obj {}
    pinner.pin(ptr)
    b.reset_timer()
    {
        let mutable n = 0
        while n < b.n {
            runtime::is_pinned(ptr as unsafe::Pointer)
            n += 1
        }
    }
    pinner.unpin()
}

export function benchmark_pinner_is_pinned_on_unpinned(mutable b: &testing::B) {
    let ptr = &Obj {}
    b.reset_timer()
    {
        let mutable n = 0
        while n < b.n {
            runtime::is_pinned(ptr as unsafe::Pointer)
            n += 1
        }
    }
}

export function benchmark_pinner_is_pinned_on_pinned_parallel(mutable b: &testing::B) {
    let mutable pinner = runtime::Pinner {}
    let ptr = &Obj {}
    pinner.pin(ptr)
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            runtime::is_pinned(ptr as unsafe::Pointer)
        }
    })
    pinner.unpin()
}

export function benchmark_pinner_is_pinned_on_unpinned_parallel(mutable b: &testing::B) {
    let ptr = &Obj {}
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            runtime::is_pinned(ptr as unsafe::Pointer)
        }
    })
}

// const string data is not in span.
export function test_pinner_const_string_data(mutable t: &testing::T) {
    let mutable pinner = runtime::Pinner {}
    let str = "test-const-string"
    let p = unsafe::string_data(str)
    let addr = p as unsafe::Pointer
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
    pinner.pin(p)
    pinner.unpin()
    if not runtime::is_pinned(addr) {
        t.common.fatal("not marked as pinned")
    }
}
