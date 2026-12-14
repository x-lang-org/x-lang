// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Lock-free stack.

// Translated from go1.27.5 src/runtime/lfstack.go
module runtime

import internal.runtime.atomic
import unsafe

// Lfstack is the head of a lock-free stack.
// The zero value of lfstack is an empty list.
// This stack is intrusive. Nodes must embed lfnode as the first field.
// The stack does not keep GC-visible pointers to nodes, so the caller
// must ensure the nodes are allocated outside the Go heap.
type Lfstack = uint64

function (head: &Lfstack).push(mutable node: &Lfnode) {
    node.pushcnt += 1
    let new = lfstack_pack(node, node.pushcnt)
    loop {
        let old = atomic::load64(head as &uint64)
        node.next = old
        if atomic::cas64(head as &uint64, old, new) {
            break
        }
    }
}

function (head: &Lfstack).pop() -> unsafe::Pointer {
    let mutable backoff: uint32 = 0
    if GOARCH == "arm64" {
        backoff = 128
    }
    loop {
        let old = atomic::load64(head as &uint64)
        if old == 0 {
            return nil
        }
        let mutable node = lfstack_unpack(old)
        let next = atomic::load64(&node.next)
        if atomic::cas64(head as &uint64, old, next) {
            return node as unsafe::Pointer
        }
        procyield(backoff)
        backoff += backoff / 2
    }
}

function (head: &Lfstack).empty() -> boolean {
    return atomic::load64(head as &uint64) == 0
}

//go:linkname lfnode_validate runtime.lfnodeValidate
// lfnode_validate panics if node is not a valid address for use with
// lfstack.push. This only needs to be called when node is allocated.
function lfnode_validate(node: &Lfnode) {
    {
        let (base, _, _) = find_object(node as unsafe::Pointer as uintptr, 0, 0)
        if base != 0 {
            throw("lfstack node allocated from the heap")
        }
    }
    lfstack_pack(node, ~(0 as uintptr))
}

//go:linkname lfstack_pack runtime.lfstackPack
function lfstack_pack(node: &Lfnode, cnt: uintptr) -> uint64 {
    return tagged_pointer_pack(node as unsafe::Pointer, cnt & ((1 << TAG_BITS) - 1)) as uint64
}

//go:linkname lfstack_unpack runtime.lfstackUnpack
function lfstack_unpack(val: uint64) -> &Lfnode {
    return (val as TaggedPointer).pointer() as &Lfnode
}
