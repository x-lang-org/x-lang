// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This example demonstrates a priority queue built using the heap interface.

// X 0.0.3 — src/container/heap/example_pq_test.x
module heap_test

import container.heap
import fmt

// An Item is something we manage in a priority queue.
export struct Item {
    value: string,
    priority: integer,
    index: integer,
}

// A PriorityQueue implements heap.Interface and holds Items.
export type PriorityQueue = [&Item]

export function (pq: PriorityQueue).len() -> integer {
    return pq.length()
}

export function (pq: PriorityQueue).less(i: integer, j: integer) -> boolean {
    return pq[i].priority > pq[j].priority
}

export function (mutable pq: PriorityQueue).swap(i: integer, j: integer) {
    (pq[i], pq[j]) = (pq[j], pq[i])
    pq[i].index = i
    pq[j].index = j
}

export function (mutable pq: &PriorityQueue).push(x: any) {
    let n = (*pq).length()
    let mutable item = assert_as<&Item>(x)
    item.index = n
    *pq = (*pq).appending(item)
}

export function (mutable pq: &PriorityQueue).pop() -> any {
    let mutable old = *pq
    let n = old.length()
    let mutable item = old[n - 1]
    old[n - 1] = nil
    item.index = -1
    *pq = old[0..<n - 1]
    return item
}

// PriorityQueue.update modifies the priority and value of an Item in the queue.
function (pq: &PriorityQueue).update(mutable item: &Item, value: string, priority: integer) {
    item.value = value
    item.priority = priority
    heap::fix(pq, item.index)
}

// This example creates a PriorityQueue with some items, adds and manipulates an item,
// and then removes the items in priority order.
export function example_priority_queue() {
    let items: {string: integer} = { "banana": 3, "apple": 2, "pear": 4 }
    let mutable pq = PriorityQueue::with_length(items.length())
    let mutable i = 0
    for (value, priority) in items {
        pq[i] = &Item { value: value, priority: priority, index: i }
        i += 1
    }
    heap::init(&pq)
    let item = &Item { value: "orange", priority: 1 }
    heap::push(&pq, item)
    pq.update(item, item.value, 5)
    while pq.len() > 0 {
        let item = assert_as<&Item>(heap::pop(&pq))
        fmt::printf("%.2d:%s ", item.priority, item.value)
    }
}
