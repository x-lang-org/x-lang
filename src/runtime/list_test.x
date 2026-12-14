// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/list_test.go
module runtime_test

import runtime
import testing
import unsafe

struct ListedVal {
    val: integer,
    a_node: runtime::ListNode,
    b_node: runtime::ListNode,
}

//go:linkname new_listed_val runtime.newListedVal
function new_listed_val(v: integer) -> &ListedVal {
    return &ListedVal { val: v }
}

//go:linkname test_list_push runtime.TestListPush
export function test_list_push(mutable t: &testing::T) {
    let head_a: runtime::ListHead = any::zero()
    head_a.init(unsafe::offsetof(ListedVal {}.a_node))
    let one = new_listed_val(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val(3)
    head_a.push(three as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedVal
    if v == nil {
        t.fatalf("pop got nil want 3")
    }
    if v.val != 3 {
        t.errorf("pop got %d want 3", v.val)
    }
    p = head_a.pop()
    v = p as &ListedVal
    if v == nil {
        t.fatalf("pop got nil want 2")
    }
    if v.val != 2 {
        t.errorf("pop got %d want 2", v.val)
    }
    p = head_a.pop()
    v = p as &ListedVal
    if v == nil {
        t.fatalf("pop got nil want 1")
    }
    if v.val != 1 {
        t.errorf("pop got %d want 1", v.val)
    }
    p = head_a.pop()
    v = p as &ListedVal
    if v != nil {
        t.fatalf("pop got %+v want nil", v)
    }
}

//go:linkname want_val runtime.wantVal
function want_val(mutable t: &testing::T, v: &ListedVal, i: integer) {
    t.helper()
    if v == nil {
        t.fatalf("listedVal got nil want %d", i)
    }
    if v.val != i {
        t.errorf("pop got %d want %d", v.val, i)
    }
}

//go:linkname test_list_remove_head runtime.TestListRemoveHead
export function test_list_remove_head(mutable t: &testing::T) {
    let head_a: runtime::ListHead = any::zero()
    head_a.init(unsafe::offsetof(ListedVal {}.a_node))
    let one = new_listed_val(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(three as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedVal
    want_val(t, v, 2)
    p = head_a.pop()
    v = p as &ListedVal
    want_val(t, v, 1)
    p = head_a.pop()
    v = p as &ListedVal
    if v != nil {
        t.fatalf("pop got %+v want nil", v)
    }
}

//go:linkname test_list_remove_middle runtime.TestListRemoveMiddle
export function test_list_remove_middle(mutable t: &testing::T) {
    let head_a: runtime::ListHead = any::zero()
    head_a.init(unsafe::offsetof(ListedVal {}.a_node))
    let one = new_listed_val(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(two as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedVal
    want_val(t, v, 3)
    p = head_a.pop()
    v = p as &ListedVal
    want_val(t, v, 1)
    p = head_a.pop()
    v = p as &ListedVal
    if v != nil {
        t.fatalf("pop got %+v want nil", v)
    }
}

//go:linkname test_list_remove_tail runtime.TestListRemoveTail
export function test_list_remove_tail(mutable t: &testing::T) {
    let head_a: runtime::ListHead = any::zero()
    head_a.init(unsafe::offsetof(ListedVal {}.a_node))
    let one = new_listed_val(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(one as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedVal
    want_val(t, v, 3)
    p = head_a.pop()
    v = p as &ListedVal
    want_val(t, v, 2)
    p = head_a.pop()
    v = p as &ListedVal
    if v != nil {
        t.fatalf("pop got %+v want nil", v)
    }
}

//go:linkname test_list_remove_all runtime.TestListRemoveAll
export function test_list_remove_all(mutable t: &testing::T) {
    let head_a: runtime::ListHead = any::zero()
    head_a.init(unsafe::offsetof(ListedVal {}.a_node))
    let one = new_listed_val(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(one as unsafe::Pointer)
    head_a.remove(two as unsafe::Pointer)
    head_a.remove(three as unsafe::Pointer)
    let p = head_a.pop()
    let v = p as &ListedVal
    if v != nil {
        t.fatalf("pop got %+v want nil", v)
    }
}

//go:linkname benchmark_list_push_pop runtime.BenchmarkListPushPop
export function benchmark_list_push_pop(mutable b: &testing::B) {
    let head: runtime::ListHead = any::zero()
    head.init(unsafe::offsetof(ListedVal {}.a_node))
    let mutable vals = ([ListedVal])::with_length(10000)
    let mutable i = 0
    while b.loop() {
        if i == vals.length() {
            for _ in 0..<vals.length() {
                head.pop()
            }
            i = 0
        }
        head.push((&vals[i]) as unsafe::Pointer)
        i += 1
    }
}
