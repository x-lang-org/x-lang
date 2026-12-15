// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/list_manual.x
module runtime

import unsafe

// ListHeadManual_inner points to the head of an intrusive doubly-linked list of
// objects.
// Prior to use, you must call init to store the offset of listNodeManual fields.
// Every object in the list should be the same type.
struct ListHeadManual_inner {
    obj: uintptr,
    initialized: boolean,
    node_offset: uintptr,
}

// ListHeadManual.init initializes the list head. off is the offset (via unsafe.Offsetof) of
// the listNodeManual field in the objects in the list.
function (mutable head: &ListHeadManual_inner).init(off: uintptr) {
    head.initialized = true
    head.node_offset = off
}

// ListNodeManual_inner is the linked list node for objects in a listHeadManual list.
// listNodeManual must be stored as a field in objects placed in the linked list.
// The offset of the field is registered via listHeadManual.init.
// For example:
// type foo struct {
// val int
// node listNodeManual
// }
// var fooHead listHeadManual
// fooHead.init(unsafe.Offsetof(foo{}.node))
struct ListNodeManual_inner {
    prev: uintptr,
    next: uintptr,
}

function (head: &ListHeadManual_inner).get_node(p: unsafe::Pointer) -> &ListNodeManual_inner {
    if not head.initialized {
        throw("runtime: uninitialized listHead")
    }
    if p == nil {
        return nil
    }
    return unsafe::add(p, head.node_offset) as &ListNodeManual_inner
}

// Returns true if the list is empty.
function (head: &ListHeadManual_inner).empty() -> boolean {
    return head.obj == 0
}

// Returns the head of the list without removing it.
function (head: &ListHeadManual_inner).head() -> unsafe::Pointer {
    return head.obj as unsafe::Pointer
}

// Push p onto the front of the list.
function (mutable head: &ListHeadManual_inner).push(p: unsafe::Pointer) {
    let mutable p_node = head.get_node(p)
    p_node.next = head.obj
    if head.obj != 0 {
        let mutable head_node = head.get_node(head.obj as unsafe::Pointer)
        head_node.prev = p as uintptr
    }
    head.obj = p as uintptr
}

// Pop removes the head of the list.
function (mutable head: &ListHeadManual_inner).pop() -> unsafe::Pointer {
    if head.obj == 0 {
        return nil
    }
    let p = head.obj as unsafe::Pointer
    let mutable p_node = head.get_node(p)
    head.obj = p_node.next
    p_node.next = 0
    if head.obj != 0 {
        let mutable head_node = head.get_node(head.obj as unsafe::Pointer)
        head_node.prev = 0
    }
    return p
}

// Remove p from the middle of the list.
function (mutable head: &ListHeadManual_inner).remove(p: unsafe::Pointer) {
    if head.obj as unsafe::Pointer == p {
        head.pop()
        return
    }
    let mutable p_node = head.get_node(p)
    let mutable prev_node = head.get_node(p_node.prev as unsafe::Pointer)
    let mutable next_node = head.get_node(p_node.next as unsafe::Pointer)
    if prev_node != nil {
        prev_node.next = p_node.next
    }
    if next_node != nil {
        next_node.prev = p_node.prev
    }
    p_node.prev = 0
    p_node.next = 0
}
