// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/sync/poolqueue.x
module sync

import sync.atomic
import unsafe

// PoolDequeue_inner is a lock-free fixed-size single-producer,
// multi-consumer queue. The single producer can both push and pop
// from the head, and consumers can pop from the tail.
// It has the added feature that it nils out unused slots to avoid
// unnecessary retention of objects. This is important for sync.Pool,
// but not typically a property considered in the literature.
struct PoolDequeue_inner {
    head_tail: atomic::Uint64,
    vals: [Eface],
}

struct Eface {
    typ: unsafe::Pointer,
    val: unsafe::Pointer,
}

const DEQUEUE_BITS = 32

// DEQUEUE_LIMIT is the maximum size of a poolDequeue.
// This must be at most (1<<dequeueBits)/2 because detecting fullness
// depends on wrapping around the ring buffer without wrapping around
// the index. We divide by 4 so this fits in an int on 32-bit.
const DEQUEUE_LIMIT = (1 << DEQUEUE_BITS) / 4

// DequeueNil is used in poolDequeue to represent interface{}(nil).
// Since we use nil to represent empty slots, we need a sentinel value
// to represent nil.
type DequeueNil = &struct {}

function (d: &PoolDequeue_inner).unpack(ptrs: uint64) -> (uint32, uint32) {
    let mutable head: uint32 = 0
    let mutable tail: uint32 = 0
    const MASK = (1 << DEQUEUE_BITS) - 1
    head = ((ptrs >> DEQUEUE_BITS) & MASK) as uint32
    tail = (ptrs & MASK) as uint32
    return (head, tail)
}

function (d: &PoolDequeue_inner).pack(head: uint32, tail: uint32) -> uint64 {
    const MASK = (1 << DEQUEUE_BITS) - 1
    return ((head as uint64) << DEQUEUE_BITS) | ((tail & MASK) as uint64)
}

// PoolDequeue.push_head_inner adds val at the head of the queue. It returns false if the
// queue is full. It must only be called by a single producer.
function (mutable d: &PoolDequeue_inner).push_head_inner(mutable val: any) -> boolean {
    let ptrs = d.head_tail.load()
    let (head, tail) = d.unpack(ptrs)
    if (tail + (d.vals.length() as uint32)) & ((1 << DEQUEUE_BITS) - 1) == head {
        return false
    }
    let mutable slot = &d.vals[head & ((d.vals.length() - 1) as uint32)]
    let typ = atomic::load_pointer(&slot.typ)
    if typ != nil {
        return false
    }
    if val == nil {
        val = nil as DequeueNil
    }
    *(slot as unsafe::Pointer as &any) = val
    d.head_tail.add(1 << DEQUEUE_BITS)
    return true
}

// PoolDequeue.pop_head_inner removes and returns the element at the head of the queue.
// It returns false if the queue is empty. It must only be called by a
// single producer.
function (mutable d: &PoolDequeue_inner).pop_head_inner() -> (any, boolean) {
    let mutable slot: &Eface = nil
    loop {
        let ptrs = d.head_tail.load()
        let (mutable head, tail) = d.unpack(ptrs)
        if tail == head {
            return (nil, false)
        }
        head -= 1
        let ptrs2 = d.pack(head, tail)
        if d.head_tail.compare_and_swap(ptrs, ptrs2) {
            slot = &d.vals[head & ((d.vals.length() - 1) as uint32)]
            break
        }
    }
    let mutable val = *(slot as unsafe::Pointer as &any)
    if val == nil as DequeueNil {
        val = nil
    }
    *slot = Eface {}
    return (val, true)
}

// PoolDequeue.pop_tail_inner removes and returns the element at the tail of the queue.
// It returns false if the queue is empty. It may be called by any
// number of consumers.
function (mutable d: &PoolDequeue_inner).pop_tail_inner() -> (any, boolean) {
    let mutable slot: &Eface = nil
    loop {
        let ptrs = d.head_tail.load()
        let (head, tail) = d.unpack(ptrs)
        if tail == head {
            return (nil, false)
        }
        let ptrs2 = d.pack(head, tail + 1)
        if d.head_tail.compare_and_swap(ptrs, ptrs2) {
            slot = &d.vals[tail & ((d.vals.length() - 1) as uint32)]
            break
        }
    }
    let mutable val = *(slot as unsafe::Pointer as &any)
    if val == nil as DequeueNil {
        val = nil
    }
    slot.val = nil
    atomic::store_pointer(&slot.typ, nil)
    return (val, true)
}

// PoolChain is a dynamically-sized version of poolDequeue.
// This is implemented as a doubly-linked list queue of poolDequeues
// where each dequeue is double the size of the previous one. Once a
// dequeue fills up, this allocates a new one and only ever pushes to
// the latest dequeue. Pops happen from the other end of the list and
// once a dequeue is exhausted, it gets removed from the list.
struct PoolChain {
    head: &PoolChainElt,
    tail: atomic::Pointer<PoolChainElt>,
}

struct PoolChainElt {
    pool_dequeue: PoolDequeue_inner,
    next: atomic::Pointer<PoolChainElt>,
    prev: atomic::Pointer<PoolChainElt>,
}

function (self_recv: &PoolChainElt).pack(head: uint32, tail: uint32) -> uint64 {
    return self_recv.pool_dequeue.pack(head, tail)
}

function (self_recv: &PoolChainElt).pop_head_inner() -> (any, boolean) {
    return self_recv.pool_dequeue.pop_head_inner()
}

function (self_recv: &PoolChainElt).pop_tail_inner() -> (any, boolean) {
    return self_recv.pool_dequeue.pop_tail_inner()
}

function (self_recv: &PoolChainElt).push_head_inner(val: any) -> boolean {
    return self_recv.pool_dequeue.push_head_inner(val)
}

function (self_recv: &PoolChainElt).unpack(ptrs: uint64) -> (uint32, uint32) {
    return self_recv.pool_dequeue.unpack(ptrs)
}

function (mutable c: &PoolChain).push_head_inner(val: any) {
    let mutable d = c.head
    if d == nil {
        // Initialize the chain.
        const INIT_SIZE = 8
        d = &PoolChainElt {}
        d.pool_dequeue.vals = ([Eface])::with_length(INIT_SIZE)
        c.head = d
        c.tail.store(d)
    }
    if d.pool_dequeue.push_head_inner(val) {
        return
    }
    let mutable new_size = d.pool_dequeue.vals.length() * 2
    if new_size >= DEQUEUE_LIMIT {
        new_size = DEQUEUE_LIMIT
    }
    let mutable d2 = &PoolChainElt {}
    d2.prev.store(d)
    d2.pool_dequeue.vals = ([Eface])::with_length(new_size)
    c.head = d2
    d.next.store(d2)
    d2.pool_dequeue.push_head_inner(val)
}

function (c: &PoolChain).pop_head_inner() -> (any, boolean) {
    let mutable d = c.head
    while d != nil {
        {
            let (val, ok) = d.pool_dequeue.pop_head_inner()
            if ok {
                return (val, ok)
            }
        }
        d = d.prev.load()
    }
    return (nil, false)
}

function (mutable c: &PoolChain).pop_tail_inner() -> (any, boolean) {
    let mutable d = c.tail.load()
    if d == nil {
        return (nil, false)
    }
    loop {
        let mutable d2 = d.next.load()
        {
            let (val, ok) = d.pool_dequeue.pop_tail_inner()
            if ok {
                return (val, ok)
            }
        }
        if d2 == nil {
            return (nil, false)
        }
        if c.tail.compare_and_swap(d, d2) {
            d2.prev.store(nil)
        }
        d = d2
    }
}
