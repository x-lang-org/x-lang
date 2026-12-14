// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/handle_test.go
module unique

import fmt
import internal.abi
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import math.rand.v2 as rand
import reflect
import runtime
import strconv
import strings
import testing
import time
import unsafe

// Set up special types. Because the internal maps are sharded by type,
// this will ensure that we're not overlapping with other tests.
type TestString = string

type TestIntArray = [integer; 4]

type TestEface = any

type TestStringArray = [string; 3]

struct TestStringStruct {
    a: string,
}

struct TestStringStructArrayStruct {
    s: [TestStringStruct; 2],
}

struct TestStruct {
    z: float,
    b: string,
}

struct TestZeroSize {}

struct TestNestedHandle {
    next: Handle<TestNestedHandle>,
    arr: [integer; 6],
}

//go:linkname test_handle unique.TestHandle
export function test_handle(t: &testing::T) {
    test_handle_inner(t, "foo" as TestString)
    test_handle_inner(t, "bar" as TestString)
    test_handle_inner(t, "" as TestString)
    test_handle_inner(t, TestIntArray { 7, 77, 777, 7777 })
    test_handle_inner(t, nil as TestEface)
    test_handle_inner(t, TestStringArray { "a", "b", "c" })
    test_handle_inner(t, TestStringStruct { a: "x" })
    test_handle_inner(t, TestStringStructArrayStruct { s: ([TestStringStruct; 2]) { TestStringStruct { a: "y" }, TestStringStruct { a: "z" } } })
    test_handle_inner(t, TestStruct { z: 0.5, b: "184" })
    test_handle_inner(t, "hello" as TestEface)
    test_handle_inner(t, struct {} as TestZeroSize)
}

function test_handle_inner<T: Comparable>(mutable t: &testing::T, value: T) {
    let name = reflect::type_for<T>().name()
    t.run(fmt::sprintf("%s/%#v", name, value), function(mutable t: &testing::T) {
        let v0 = make(value)
        let v1 = make(value)
        if v0.value() != v1.value() {
            t.error("v0.Value != v1.Value")
        }
        if v0.value() != value {
            t.errorf("v0.Value not %#v", value)
        }
        if v0 != v1 {
            t.error("v0 != v1")
        }
        drain_maps<T>(t)
        check_maps_for(t, value)
    })
}

// drain_maps ensures that the internal maps are drained.
function drain_maps<T: Comparable>(mutable t: &testing::T) {
    t.helper()
    if unsafe::sizeof(*(&T::zero())) == 0 {
        return
    }
    drain_cleanup_queue(t)
}

//go:linkname drain_cleanup_queue unique.drainCleanupQueue
function drain_cleanup_queue(mutable t: &testing::T) {
    t.helper()
    runtime::gc()
    runtime_block_until_empty_cleanup_queue((5 * time::SECOND) as int64)
}

function check_maps_for<T: Comparable>(mutable t: &testing::T, value: T) {
    let typ = abi::type_for<T>()
    let (a, ok) = unique_maps.load(typ)
    if not ok {
        return
    }
    let mutable m = assert_as<&UniqueMap<T>>(a)
    let p = m.canon_map.load(value)
    if p != nil {
        t.errorf("value %v still referenced by a handle (or tiny block?): internal pointer %p", value, p)
    }
}

//go:linkname test_make_clones_strings unique.TestMakeClonesStrings
export function test_make_clones_strings(mutable t: &testing::T) {
    let s = strings::clone("abcdefghijklmnopqrstuvwxyz")
    let ran = Channel<boolean>::new()
    runtime::add_cleanup(unsafe::string_data(s), function(ch: Channel<boolean>) {
        ch.send(true)
    }, ran)
    let h = make(s)
    runtime::gc()
    wait race {
        time::after(1 * time::SECOND).receive() => {
            t.fatal("string was improperly retained")
        }
        ran.receive() => {
        }
    }
    runtime::keep_alive(h)
}

//go:linkname test_handle_unsafe_string unique.TestHandleUnsafeString
export function test_handle_unsafe_string(mutable t: &testing::T) {
    let mutable test_data: [string] = nil
    for i in 0..<1024 {
        test_data = test_data.appending(strconv::itoa(i))
    }
    let mutable buf: [byte] = nil
    let mutable handles: [Handle<string>] = nil
    for s in test_data {
        if buf.length() < s.length() {
            buf = ([byte])::with_length(s.length() * 2)
        }
        buf.copy_from(s)
        let sbuf = unsafe::string(&buf[0], s.length())
        handles = handles.appending(make(sbuf))
    }
    for (i, s) in test_data {
        let h = make(s)
        if handles[i].value() != h.value() {
            t.fatal("unsafe string improperly retained internally")
        }
    }
}

//go:linkname nest_handle unique.nestHandle
function nest_handle(n: TestNestedHandle) -> TestNestedHandle {
    return TestNestedHandle { next: make(n), arr: n.arr }
}

//go:linkname test_nested_handle unique.TestNestedHandle
export function test_nested_handle(mutable t: &testing::T) {
    let n0 = TestNestedHandle { arr: ([integer; 6]) { 1, 2, 3, 4, 5, 6 } }
    let n1 = nest_handle(n0)
    let n2 = nest_handle(n1)
    let n3 = nest_handle(n2)
    {
        let v = n3.next.value()
        if v != n2 {
            t.errorf("n3.Value != n2: %#v vs. %#v", v, n2)
        }
    }
    {
        let v = n2.next.value()
        if v != n1 {
            t.errorf("n2.Value != n1: %#v vs. %#v", v, n1)
        }
    }
    {
        let v = n1.next.value()
        if v != n0 {
            t.errorf("n1.Value != n0: %#v vs. %#v", v, n0)
        }
    }
    drain_maps<TestNestedHandle>(t)
    check_maps_for(t, n0)
}

// Implemented in runtime.
// Used only by tests.
//go:linkname runtime_block_until_empty_cleanup_queue unique.runtime_blockUntilEmptyCleanupQueue
extern function runtime_block_until_empty_cleanup_queue(timeout: int64) -> boolean

//go:linkname random_number unique.randomNumber
let random_number = rand::int_n(1000000) + 1000000

//go:linkname heap_bytes unique.heapBytes
let mutable heap_bytes = new_heap_bytes()

//go:linkname heap_string unique.heapString
let mutable heap_string = new_heap_string()

//go:linkname string_handle unique.stringHandle
let mutable string_handle: Handle<string>

//go:linkname int_handle unique.intHandle
let mutable int_handle: Handle<integer>

//go:linkname any_handle unique.anyHandle
let mutable any_handle: Handle<any>

//go:linkname pair_handle unique.pairHandle
let mutable pair_handle: Handle<[string; 2]>

//go:linkname test_make_allocs unique.TestMakeAllocs
export function test_make_allocs(t: &testing::T) {
    let mutable errorf = t.errorf
    if race::ENABLED or msan::ENABLED or asan::ENABLED or testenv::optimization_off() {
        errorf = t.logf
    }
    let tests: [struct { name: string, allocs: integer, f: () -> unit }] = [struct { name: string, allocs: integer, f: () -> unit } { name: "create heap bytes", allocs: 1, f: function() {
        heap_bytes = new_heap_bytes()
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "create heap string", allocs: 2, f: function() {
        heap_string = new_heap_string()
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "static string", allocs: 0, f: function() {
        string_handle = make("this string is statically allocated")
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "heap string", allocs: 0, f: function() {
        string_handle = make(heap_string)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "stack string", allocs: 0, f: function() {
        let mutable b: [byte; 16] = ([byte; 16])::zero()
        b[8] = 'a'
        string_handle = make(b[..] as string)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "bytes", allocs: 0, f: function() {
        string_handle = make(heap_bytes as string)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "bytes truncated short", allocs: 0, f: function() {
        string_handle = make(heap_bytes[..<16] as string)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "bytes truncated long", allocs: 0, f: function() {
        string_handle = make(heap_bytes[..<40] as string)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "string to any", allocs: 1, f: function() {
        any_handle = make<any>(heap_string)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "large number", allocs: 0, f: function() {
        int_handle = make(random_number)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "large number to any", allocs: 1, f: function() {
        any_handle = make<any>(random_number)
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "pair", allocs: 0, f: function() {
        pair_handle = make(([string; 2]) { heap_string, heap_string })
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "pair from stack", allocs: 0, f: function() {
        let mutable b: [byte; 16] = ([byte; 16])::zero()
        b[8] = 'a'
        pair_handle = make(([string; 2]) { b[..] as string, b[..] as string })
    } }, struct { name: string, allocs: integer, f: () -> unit } { name: "pair to any", allocs: 1, f: function() {
        any_handle = make<any>(([string; 2]) { heap_string, heap_string })
    } }]
    for tt in tests {
        let allocs = testing::allocs_per_run(100, tt.f)
        if allocs != tt.allocs as float {
            errorf("%s: got %v allocs, want %v", tt.name, allocs, tt.allocs)
        }
    }
}

//go:linkname new_heap_bytes unique.newHeapBytes
//go:noinline
function new_heap_bytes() -> [byte] {
    const N = 100
    let mutable b = ([byte])::with_length(N)
    for i in 0..<b.length() {
        b[i] = i as byte
    }
    return b
}

//go:linkname new_heap_string unique.newHeapString
//go:noinline
function new_heap_string() -> string {
    return new_heap_bytes() as string
}
