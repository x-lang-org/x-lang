// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/list_manual_test.go
module runtime_test

import internal.runtime.sys
import runtime
import testing
import unsafe

struct ListedValManual {
    val: integer,
    a_node: runtime::ListNodeManual,
    b_node: runtime::ListNodeManual,
}

// ListHeadManual is intended to be used with objects where the lifetime of the
// object is managed explicitly, so it is OK to store as uintptr.
// This means that our test values must outlive the test, and must not live on
// the stack (which may move).
let mutable all_listed_val_manual: [&ListedValManual] = nil

function new_listed_val_manual(v: integer) -> &ListedValManual {
    let lv = &ListedValManual { val: v }
    all_listed_val_manual = all_listed_val_manual.appending(lv)
    return lv
}

export function test_list_manual_push(mutable t: &testing::T) {
    let head_a: runtime::ListHeadManual = any::zero()
    head_a.init(unsafe::offsetof(ListedValManual {}.a_node))
    let one = new_listed_val_manual(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_manual(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_manual(3)
    head_a.push(three as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValManual
    if v == nil {
        t.common.fatalf("pop got nil want 3")
    }
    if v.val != 3 {
        t.common.errorf("pop got %d want 3", v.val)
    }
    p = head_a.pop()
    v = p as &ListedValManual
    if v == nil {
        t.common.fatalf("pop got nil want 2")
    }
    if v.val != 2 {
        t.common.errorf("pop got %d want 2", v.val)
    }
    p = head_a.pop()
    v = p as &ListedValManual
    if v == nil {
        t.common.fatalf("pop got nil want 1")
    }
    if v.val != 1 {
        t.common.errorf("pop got %d want 1", v.val)
    }
    p = head_a.pop()
    v = p as &ListedValManual
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
    runtime::keep_alive(one)
    runtime::keep_alive(two)
    runtime::keep_alive(three)
}

function want_val_manual(mutable t: &testing::T, v: &ListedValManual, i: integer) {
    t.common.helper()
    if v == nil {
        t.common.fatalf("listedVal got nil want %d", i)
    }
    if v.val != i {
        t.common.errorf("pop got %d want %d", v.val, i)
    }
}

export function test_list_manual_remove_head(mutable t: &testing::T) {
    let head_a: runtime::ListHeadManual = any::zero()
    head_a.init(unsafe::offsetof(ListedValManual {}.a_node))
    let one = new_listed_val_manual(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_manual(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_manual(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(three as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValManual
    want_val_manual(t, v, 2)
    p = head_a.pop()
    v = p as &ListedValManual
    want_val_manual(t, v, 1)
    p = head_a.pop()
    v = p as &ListedValManual
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
    runtime::keep_alive(one)
    runtime::keep_alive(two)
    runtime::keep_alive(three)
}

export function test_list_manual_remove_middle(mutable t: &testing::T) {
    let head_a: runtime::ListHeadManual = any::zero()
    head_a.init(unsafe::offsetof(ListedValManual {}.a_node))
    let one = new_listed_val_manual(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_manual(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_manual(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(two as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValManual
    want_val_manual(t, v, 3)
    p = head_a.pop()
    v = p as &ListedValManual
    want_val_manual(t, v, 1)
    p = head_a.pop()
    v = p as &ListedValManual
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
    runtime::keep_alive(one)
    runtime::keep_alive(two)
    runtime::keep_alive(three)
}

export function test_list_manual_remove_tail(mutable t: &testing::T) {
    let head_a: runtime::ListHeadManual = any::zero()
    head_a.init(unsafe::offsetof(ListedValManual {}.a_node))
    let one = new_listed_val_manual(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_manual(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_manual(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(one as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValManual
    want_val_manual(t, v, 3)
    p = head_a.pop()
    v = p as &ListedValManual
    want_val_manual(t, v, 2)
    p = head_a.pop()
    v = p as &ListedValManual
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
    runtime::keep_alive(one)
    runtime::keep_alive(two)
    runtime::keep_alive(three)
}

export function test_list_manual_remove_all(mutable t: &testing::T) {
    let head_a: runtime::ListHeadManual = any::zero()
    head_a.init(unsafe::offsetof(ListedValManual {}.a_node))
    let one = new_listed_val_manual(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_manual(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_manual(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(one as unsafe::Pointer)
    head_a.remove(two as unsafe::Pointer)
    head_a.remove(three as unsafe::Pointer)
    let p = head_a.pop()
    let v = p as &ListedValManual
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
    runtime::keep_alive(one)
    runtime::keep_alive(two)
    runtime::keep_alive(three)
}

struct ListedValNIH {
    _not_in_heap: sys::NotInHeap,
    listed_val_manual: ListedValManual,
}

function new_listed_val_nih(v: integer) -> &ListedValNIH {
    let mutable l = runtime::persistent_alloc(unsafe::sizeof(ListedValNIH {}), unsafe::alignof(ListedValNIH {})) as &ListedValNIH
    l.val = v
    return l
}

function new_list_head_nih() -> &runtime::ListHeadManual {
    return (*runtime::list_head_manual)(runtime::persistent_alloc(unsafe::sizeof(runtime::ListHeadManual {}), unsafe::alignof(runtime::ListHeadManual {})))
}

export function test_list_nih_push(mutable t: &testing::T) {
    let head_a = new_list_head_nih()
    head_a.init(unsafe::offsetof(ListedValNIH {}.listed_val_manual.a_node))
    let one = new_listed_val_nih(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_nih(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_nih(3)
    head_a.push(three as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValNIH
    if v == nil {
        t.common.fatalf("pop got nil want 3")
    }
    if v.val != 3 {
        t.common.errorf("pop got %d want 3", v.val)
    }
    p = head_a.pop()
    v = p as &ListedValNIH
    if v == nil {
        t.common.fatalf("pop got nil want 2")
    }
    if v.val != 2 {
        t.common.errorf("pop got %d want 2", v.val)
    }
    p = head_a.pop()
    v = p as &ListedValNIH
    if v == nil {
        t.common.fatalf("pop got nil want 1")
    }
    if v.val != 1 {
        t.common.errorf("pop got %d want 1", v.val)
    }
    p = head_a.pop()
    v = p as &ListedValNIH
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
}

function want_val_nih(mutable t: &testing::T, v: &ListedValNIH, i: integer) {
    t.common.helper()
    if v == nil {
        t.common.fatalf("listedVal got nil want %d", i)
    }
    if v.listed_val_manual.val != i {
        t.common.errorf("pop got %d want %d", v.listed_val_manual.val, i)
    }
}

export function test_list_nih_remove_head(mutable t: &testing::T) {
    let head_a = new_list_head_nih()
    head_a.init(unsafe::offsetof(ListedValNIH {}.listed_val_manual.a_node))
    let one = new_listed_val_nih(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_nih(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_nih(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(three as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValNIH
    want_val_nih(t, v, 2)
    p = head_a.pop()
    v = p as &ListedValNIH
    want_val_nih(t, v, 1)
    p = head_a.pop()
    v = p as &ListedValNIH
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
}

export function test_list_nih_remove_middle(mutable t: &testing::T) {
    let head_a = new_list_head_nih()
    head_a.init(unsafe::offsetof(ListedValNIH {}.listed_val_manual.a_node))
    let one = new_listed_val_nih(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_nih(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_nih(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(two as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValNIH
    want_val_nih(t, v, 3)
    p = head_a.pop()
    v = p as &ListedValNIH
    want_val_nih(t, v, 1)
    p = head_a.pop()
    v = p as &ListedValNIH
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
}

export function test_list_nih_remove_tail(mutable t: &testing::T) {
    let head_a = new_list_head_nih()
    head_a.init(unsafe::offsetof(ListedValNIH {}.listed_val_manual.a_node))
    let one = new_listed_val_nih(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_nih(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_nih(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(one as unsafe::Pointer)
    let mutable p = head_a.pop()
    let mutable v = p as &ListedValNIH
    want_val_nih(t, v, 3)
    p = head_a.pop()
    v = p as &ListedValNIH
    want_val_nih(t, v, 2)
    p = head_a.pop()
    v = p as &ListedValNIH
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
}

export function test_list_nih_remove_all(mutable t: &testing::T) {
    let head_a = new_list_head_nih()
    head_a.init(unsafe::offsetof(ListedValNIH {}.listed_val_manual.a_node))
    let one = new_listed_val_nih(1)
    head_a.push(one as unsafe::Pointer)
    let two = new_listed_val_nih(2)
    head_a.push(two as unsafe::Pointer)
    let three = new_listed_val_nih(3)
    head_a.push(three as unsafe::Pointer)
    head_a.remove(one as unsafe::Pointer)
    head_a.remove(two as unsafe::Pointer)
    head_a.remove(three as unsafe::Pointer)
    let p = head_a.pop()
    let v = p as &ListedValNIH
    if v != nil {
        t.common.fatalf("pop got %+v want nil", v)
    }
}
