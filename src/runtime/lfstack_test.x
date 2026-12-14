// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/lfstack_test.go
module runtime_test

import math.rand
import runtime as .
import testing
import unsafe

export struct MyNode {
    export lf_node: LFNode,
    data: integer,
}

//go:linkname alloc_my_node runtime.allocMyNode
// alloc_my_node allocates nodes that are stored in an lfstack
// outside the Go heap.
// We require lfstack objects to live outside the heap so that
// checkptr passes on the unsafe shenanigans used.
function alloc_my_node(data: integer) -> &MyNode {
    let mutable n = persistent_alloc(unsafe::sizeof(MyNode {}), tag_align) as &MyNode
    lf_node_validate(&n.lf_node)
    n.data = data
    return n
}

//go:linkname from_my_node runtime.fromMyNode
function from_my_node(node: &MyNode) -> &LFNode {
    return (*lf_node)(node as unsafe::Pointer)
}

//go:linkname to_my_node runtime.toMyNode
function to_my_node(node: &LFNode) -> &MyNode {
    return node as unsafe::Pointer as &MyNode
}

let mutable global: any

//go:linkname test_lf_stack runtime.TestLFStack
export function test_lf_stack(mutable t: &testing::T) {
    let stack = &uint64::zero()
    global = stack
    if lf_stack_pop(stack) != nil {
        t.fatalf("stack is not empty")
    }
    let mutable node = alloc_my_node(42)
    lf_stack_push(stack, from_my_node(node))
    node = alloc_my_node(43)
    lf_stack_push(stack, from_my_node(node))
    node = to_my_node(lf_stack_pop(stack))
    if node == nil {
        t.fatalf("stack is empty")
    }
    if node.data != 43 {
        t.fatalf("no lifo")
    }
    node = to_my_node(lf_stack_pop(stack))
    if node == nil {
        t.fatalf("stack is empty")
    }
    if node.data != 42 {
        t.fatalf("no lifo")
    }
    if lf_stack_pop(stack) != nil {
        t.fatalf("stack is not empty")
    }
    if *stack != 0 {
        t.fatalf("stack is not empty")
    }
}

//go:linkname test_lf_stack_stress runtime.TestLFStackStress
export function test_lf_stack_stress(mutable t: &testing::T) {
    const K = 100
    let p_1 = 4 * gomaxprocs(-1)
    let mutable n = 100000
    if testing::short() {
        n /= 10
    }
    let stacks = ([&uint64; 2]) { &uint64::zero(), &uint64::zero() }
    let mutable sum = 0
    {
        let mutable i = 0
        while i < K {
            sum += i
            let node = alloc_my_node(i)
            lf_stack_push(stacks[i % 2], from_my_node(node))
            i += 1
        }
    }
    let c = Channel<boolean>::new(p_1)
    {
        let mutable p = 0
        while p < p_1 {
            concurrently { function() {
                let mutable r = rand::new(rand::new_source(rand::int63()))
                {
                    let mutable i = 0
                    while i < n {
                        let node = to_my_node(lf_stack_pop(stacks[r.intn(2)]))
                        if node != nil {
                            lf_stack_push(stacks[r.intn(2)], from_my_node(node))
                        }
                        i += 1
                    }
                }
                c.send(true)
            }() }
            p += 1
        }
    }
    {
        let mutable i = 0
        while i < p_1 {
            c.receive()
            i += 1
        }
    }
    let mutable sum2 = 0
    let mutable cnt = 0
    {
        let mutable i = 0
        while i < 2 {
            loop {
                let mutable node = to_my_node(lf_stack_pop(stacks[i]))
                if node == nil {
                    break
                }
                cnt += 1
                sum2 += node.data
                node.next = 0
            }
            i += 1
        }
    }
    if cnt != K {
        t.fatalf("Wrong number of nodes %d/%d", cnt, K)
    }
    if sum2 != sum {
        t.fatalf("Wrong sum %d/%d", sum2, sum)
    }
}
