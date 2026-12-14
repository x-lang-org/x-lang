// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/container/list/list_test.go
module list

import testing

function check_list_len(mutable t: &testing::T, mutable l: &List, len: integer) -> boolean {
    {
        let n = l.len()
        if n != len {
            t.common.errorf("l.Len() = %d, want %d", n, len)
            return false
        }
    }
    return true
}

function check_list_pointers(mutable t: &testing::T, mutable l: &List, es: [&Element]) {
    let root = &l.root
    if not check_list_len(t, l, es.length()) {
        return
    }
    if es.length() == 0 {
        if (l.root.next_field != nil and l.root.next_field != root) or (l.root.prev_field != nil and l.root.prev_field != root) {
            t.common.errorf("l.root.next = %p, l.root.prev = %p; both should both be nil or %p", l.root.next_field, l.root.prev_field, root)
        }
        return
    }
    for (i, e) in es {
        let mutable prev = root
        let mutable prev_1 = nil as &Element
        if i > 0 {
            prev = es[i - 1]
            prev_1 = prev
        }
        {
            let p = e.prev_field
            if p != prev {
                t.common.errorf("elt[%d](%p).prev = %p, want %p", i, e, p, prev)
            }
        }
        {
            let p = e.prev()
            if p != prev_1 {
                t.common.errorf("elt[%d](%p).Prev() = %p, want %p", i, e, p, prev_1)
            }
        }
        let mutable next = root
        let mutable next_1 = nil as &Element
        if i < es.length() - 1 {
            next = es[i + 1]
            next_1 = next
        }
        {
            let n = e.next_field
            if n != next {
                t.common.errorf("elt[%d](%p).next = %p, want %p", i, e, n, next)
            }
        }
        {
            let n = e.next()
            if n != next_1 {
                t.common.errorf("elt[%d](%p).Next() = %p, want %p", i, e, n, next_1)
            }
        }
    }
}

export function test_list(mutable t: &testing::T) {
    let mutable l = new()
    check_list_pointers(t, l, [])
    let e = l.push_front("a")
    check_list_pointers(t, l, [e])
    l.move_to_front(e)
    check_list_pointers(t, l, [e])
    l.move_to_back(e)
    check_list_pointers(t, l, [e])
    l.remove(e)
    check_list_pointers(t, l, [])
    let mutable e2 = l.push_front(2)
    let e1 = l.push_front(1)
    let e3 = l.push_back(3)
    let e4 = l.push_back("banana")
    check_list_pointers(t, l, [e1, e2, e3, e4])
    l.remove(e2)
    check_list_pointers(t, l, [e1, e3, e4])
    l.move_to_front(e3)
    check_list_pointers(t, l, [e3, e1, e4])
    l.move_to_front(e1)
    l.move_to_back(e3)
    check_list_pointers(t, l, [e1, e4, e3])
    l.move_to_front(e3)
    check_list_pointers(t, l, [e3, e1, e4])
    l.move_to_front(e3)
    check_list_pointers(t, l, [e3, e1, e4])
    l.move_to_back(e3)
    check_list_pointers(t, l, [e1, e4, e3])
    l.move_to_back(e3)
    check_list_pointers(t, l, [e1, e4, e3])
    e2 = l.insert_before(2, e1)
    check_list_pointers(t, l, [e2, e1, e4, e3])
    l.remove(e2)
    e2 = l.insert_before(2, e4)
    check_list_pointers(t, l, [e1, e2, e4, e3])
    l.remove(e2)
    e2 = l.insert_before(2, e3)
    check_list_pointers(t, l, [e1, e4, e2, e3])
    l.remove(e2)
    e2 = l.insert_after(2, e1)
    check_list_pointers(t, l, [e1, e2, e4, e3])
    l.remove(e2)
    e2 = l.insert_after(2, e4)
    check_list_pointers(t, l, [e1, e4, e2, e3])
    l.remove(e2)
    e2 = l.insert_after(2, e3)
    check_list_pointers(t, l, [e1, e4, e3, e2])
    l.remove(e2)
    let mutable sum = 0
    {
        let mutable e = l.front()
        while e != nil {
            {
                let (i, ok) = try_as<integer>(e.value)
                if ok {
                    sum += i
                }
            }
            e = e.next()
        }
    }
    if sum != 4 {
        t.common.errorf("sum over l = %d, want 4", sum)
    }
    let mutable next: &Element = nil
    {
        let mutable e = l.front()
        while e != nil {
            next = e.next()
            l.remove(e)
            e = next
        }
    }
    check_list_pointers(t, l, [])
}

function check_list(mutable t: &testing::T, mutable l: &List, es: [any]) {
    if not check_list_len(t, l, es.length()) {
        return
    }
    let mutable i = 0
    {
        let mutable e = l.front()
        while e != nil {
            let le = assert_as<integer>(e.value)
            if le != es[i] {
                t.common.errorf("elt[%d].Value = %v, want %v", i, le, es[i])
            }
            i += 1
            e = e.next()
        }
    }
}

export function test_extending(t: &testing::T) {
    let mutable l1 = new()
    let mutable l2 = new()
    l1.push_back(1)
    l1.push_back(2)
    l1.push_back(3)
    l2.push_back(4)
    l2.push_back(5)
    let mutable l3 = new()
    l3.push_back_list(l1)
    check_list(t, l3, [1, 2, 3])
    l3.push_back_list(l2)
    check_list(t, l3, [1, 2, 3, 4, 5])
    l3 = new()
    l3.push_front_list(l2)
    check_list(t, l3, [4, 5])
    l3.push_front_list(l1)
    check_list(t, l3, [1, 2, 3, 4, 5])
    check_list(t, l1, [1, 2, 3])
    check_list(t, l2, [4, 5])
    l3 = new()
    l3.push_back_list(l1)
    check_list(t, l3, [1, 2, 3])
    l3.push_back_list(l3)
    check_list(t, l3, [1, 2, 3, 1, 2, 3])
    l3 = new()
    l3.push_front_list(l1)
    check_list(t, l3, [1, 2, 3])
    l3.push_front_list(l3)
    check_list(t, l3, [1, 2, 3, 1, 2, 3])
    l3 = new()
    l1.push_back_list(l3)
    check_list(t, l1, [1, 2, 3])
    l1.push_front_list(l3)
    check_list(t, l1, [1, 2, 3])
}

export function test_remove(t: &testing::T) {
    let mutable l = new()
    let e1 = l.push_back(1)
    let e2 = l.push_back(2)
    check_list_pointers(t, l, [e1, e2])
    let e = l.front()
    l.remove(e)
    check_list_pointers(t, l, [e2])
    l.remove(e)
    check_list_pointers(t, l, [e2])
}

export function test_issue4103(mutable t: &testing::T) {
    let mutable l1 = new()
    l1.push_back(1)
    l1.push_back(2)
    let mutable l2 = new()
    l2.push_back(3)
    l2.push_back(4)
    let e = l1.front()
    l2.remove(e)
    {
        let n = l2.len()
        if n != 2 {
            t.common.errorf("l2.Len() = %d, want 2", n)
        }
    }
    l1.insert_before(8, e)
    {
        let n = l1.len()
        if n != 3 {
            t.common.errorf("l1.Len() = %d, want 3", n)
        }
    }
}

export function test_issue6349(mutable t: &testing::T) {
    let mutable l = new()
    l.push_back(1)
    l.push_back(2)
    let mutable e = l.front()
    l.remove(e)
    if e.value != 1 {
        t.common.errorf("e.value = %d, want 1", e.value)
    }
    if e.next() != nil {
        t.common.errorf("e.Next() != nil")
    }
    if e.prev() != nil {
        t.common.errorf("e.Prev() != nil")
    }
}

export function test_move(t: &testing::T) {
    let mutable l = new()
    let mutable e1 = l.push_back(1)
    let mutable e2 = l.push_back(2)
    let mutable e3 = l.push_back(3)
    let mutable e4 = l.push_back(4)
    l.move_after(e3, e3)
    check_list_pointers(t, l, [e1, e2, e3, e4])
    l.move_before(e2, e2)
    check_list_pointers(t, l, [e1, e2, e3, e4])
    l.move_after(e3, e2)
    check_list_pointers(t, l, [e1, e2, e3, e4])
    l.move_before(e2, e3)
    check_list_pointers(t, l, [e1, e2, e3, e4])
    l.move_before(e2, e4)
    check_list_pointers(t, l, [e1, e3, e2, e4])
    (e2, e3) = (e3, e2)
    l.move_before(e4, e1)
    check_list_pointers(t, l, [e4, e1, e2, e3])
    (e1, e2, e3, e4) = (e4, e1, e2, e3)
    l.move_after(e4, e1)
    check_list_pointers(t, l, [e1, e4, e2, e3])
    (e2, e3, e4) = (e4, e2, e3)
    l.move_after(e2, e3)
    check_list_pointers(t, l, [e1, e3, e2, e4])
}

// Test PushFront, PushBack, PushFrontList, PushBackList with uninitialized List
export function test_zero_list(t: &testing::T) {
    let mutable l1 = &List {}
    l1.push_front(1)
    check_list(t, l1, [1])
    let mutable l2 = &List {}
    l2.push_back(1)
    check_list(t, l2, [1])
    let mutable l3 = &List {}
    l3.push_front_list(l1)
    check_list(t, l3, [1])
    let mutable l4 = &List {}
    l4.push_back_list(l2)
    check_list(t, l4, [1])
}

// Test that a list l is not modified when calling InsertBefore with a mark that is not an element of l.
export function test_insert_before_unknown_mark(t: &testing::T) {
    let mutable l = List {}
    l.push_back(1)
    l.push_back(2)
    l.push_back(3)
    l.insert_before(1, &Element {})
    check_list(t, &l, [1, 2, 3])
}

// Test that a list l is not modified when calling InsertAfter with a mark that is not an element of l.
export function test_insert_after_unknown_mark(t: &testing::T) {
    let mutable l = List {}
    l.push_back(1)
    l.push_back(2)
    l.push_back(3)
    l.insert_after(1, &Element {})
    check_list(t, &l, [1, 2, 3])
}

// Test that a list l is not modified when calling MoveAfter or MoveBefore with a mark that is not an element of l.
export function test_move_unknown_mark(t: &testing::T) {
    let mutable l1 = List {}
    let e1 = l1.push_back(1)
    let mutable l2 = List {}
    let e2 = l2.push_back(2)
    l1.move_after(e1, e2)
    check_list(t, &l1, [1])
    check_list(t, &l2, [2])
    l1.move_before(e1, e2)
    check_list(t, &l1, [1])
    check_list(t, &l2, [2])
}
