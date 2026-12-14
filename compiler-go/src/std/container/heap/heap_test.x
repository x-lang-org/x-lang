module std.container.heap_test

import std.container.heap
import testing

type IntHeap = [integer]

export function (h: IntHeap).len() -> integer { return h.length() }
export function (h: IntHeap).less(i: integer, j: integer) -> boolean { return h[i] < h[j] }
export function (mutable h: IntHeap).swap(i: integer, j: integer) {
    (h[i], h[j]) = (h[j], h[i])
}
export function (mutable h: &IntHeap).push(x: any) {
    *h = (*h).appending(assert_as<integer>(x))
}
export function (mutable h: &IntHeap).pop() -> any {
    let old = *h
    let n = old.length()
    let x = old[n - 1]
    *h = old[..<n - 1]
    return x
}

export function test_heap_ops(t: &testing::T) {
    let mutable h = IntHeap([5, 1, 9, 3])
    heap::init(&h)
    heap::push(&h, 0)
    heap::push(&h, 4)
    if h[0] != 0 {
        t.Errorf("heap min = %d, want 0", h[0])
    }
    let p0 = assert_as<integer>(heap::pop(&h))
    let p1 = assert_as<integer>(heap::pop(&h))
    let p2 = assert_as<integer>(heap::pop(&h))
    if p0 != 0 or p1 != 1 or p2 != 3 {
        t.Errorf("popped order = %d %d %d", p0, p1, p2)
    }
}
