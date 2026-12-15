// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/list.x
module runtime

import unsafe

// ListHead_inner points to the head of an intrusive doubly-linked list.
// Prior to use, you must call init to store the offset of listNode fields.
// Every object in the list should be the same type.
struct ListHead_inner {
    obj: unsafe::Pointer,
    initialized: boolean,
    node_offset: uintptr,
}

// ListHead.init initializes the list head. off is the offset (via unsafe.Offsetof) of
// the listNode field in the objects in the list.
function (mutable head: &ListHead_inner).init(off: uintptr) {
    head.initialized = true
    head.node_offset = off
}

// ListNode_inner is the linked list node for objects in a listHead list.
// listNode must be stored as a field in objects placed in the linked list. The
// offset of the field is registered via listHead.init.
// For example:
// type foo struct {
// val int
// node listNode
// }
// var fooHead listHead
// fooHead.init(unsafe.Offsetof(foo{}.node))
struct ListNode_inner {
    prev: unsafe::Pointer,
    next: unsafe::Pointer,
}

function (head: &ListHead_inner).get_node(p: unsafe::Pointer) -> &ListNode_inner {
    if not head.initialized {
        throw("runtime: uninitialized listHead")
    }
    if p == nil {
        return nil
    }
    return unsafe::add(p, head.node_offset) as &ListNode_inner
}

// Returns true if the list is empty.
function (head: &ListHead_inner).empty() -> boolean {
    return head.obj == nil
}

// Returns the head of the list without removing it.
function (head: &ListHead_inner).head() -> unsafe::Pointer {
    return head.obj
}

// Push p onto the front of the list.
function (mutable head: &ListHead_inner).push(p: unsafe::Pointer) {
    let mutable p_node = head.get_node(p)
    p_node.next = head.obj
    if head.obj != nil {
        let mutable head_node = head.get_node(head.obj)
        head_node.prev = p
    }
    head.obj = p
}

// Pop removes the head of the list.
function (mutable head: &ListHead_inner).pop() -> unsafe::Pointer {
    if head.obj == nil {
        return nil
    }
    let p = head.obj
    let mutable p_node = head.get_node(p)
    head.obj = p_node.next
    p_node.next = nil
    if head.obj != nil {
        let mutable head_node = head.get_node(head.obj)
        head_node.prev = nil
    }
    return p
}

// Remove p from the middle of the list.
function (mutable head: &ListHead_inner).remove(p: unsafe::Pointer) {
    if head.obj == p {
        head.pop()
        return
    }
    let mutable p_node = head.get_node(p)
    let mutable prev_node = head.get_node(p_node.prev)
    let mutable next_node = head.get_node(p_node.next)
    if prev_node != nil {
        prev_node.next = p_node.next
    }
    if next_node != nil {
        next_node.prev = p_node.prev
    }
    p_node.prev = nil
    p_node.next = nil
}
