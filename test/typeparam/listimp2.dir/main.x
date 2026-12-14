// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/listimp2.dir/main.x
module main

import "./a"
import fmt
import strconv

export function test_list() {
    let l = a::new<string>()
    a::check_list_pointers(l, nil as [&a::Element<string>])
    let e = l.push_front("a")
    a::check_list_pointers(l, [e])
    l.move_to_front(e)
    a::check_list_pointers(l, [e])
    l.move_to_back(e)
    a::check_list_pointers(l, [e])
    l.remove(e)
    a::check_list_pointers(l, nil as [&a::Element<string>])
    let l2 = a::new<integer>()
    let mutable e2 = l2.push_front(2)
    let e1 = l2.push_front(1)
    let e3 = l2.push_back(3)
    let e4 = l2.push_back(600)
    a::check_list_pointers(l2, [e1, e2, e3, e4])
    l2.remove(e2)
    a::check_list_pointers(l2, [e1, e3, e4])
    l2.move_to_front(e3)
    a::check_list_pointers(l2, [e3, e1, e4])
    l2.move_to_front(e1)
    l2.move_to_back(e3)
    a::check_list_pointers(l2, [e1, e4, e3])
    l2.move_to_front(e3)
    a::check_list_pointers(l2, [e3, e1, e4])
    l2.move_to_front(e3)
    a::check_list_pointers(l2, [e3, e1, e4])
    l2.move_to_back(e3)
    a::check_list_pointers(l2, [e1, e4, e3])
    l2.move_to_back(e3)
    a::check_list_pointers(l2, [e1, e4, e3])
    e2 = l2.insert_before(2, e1)
    a::check_list_pointers(l2, [e2, e1, e4, e3])
    l2.remove(e2)
    e2 = l2.insert_before(2, e4)
    a::check_list_pointers(l2, [e1, e2, e4, e3])
    l2.remove(e2)
    e2 = l2.insert_before(2, e3)
    a::check_list_pointers(l2, [e1, e4, e2, e3])
    l2.remove(e2)
    e2 = l2.insert_after(2, e1)
    a::check_list_pointers(l2, [e1, e2, e4, e3])
    l2.remove(e2)
    e2 = l2.insert_after(2, e4)
    a::check_list_pointers(l2, [e1, e4, e2, e3])
    l2.remove(e2)
    e2 = l2.insert_after(2, e3)
    a::check_list_pointers(l2, [e1, e4, e3, e2])
    l2.remove(e2)
    let mutable sum = 0
    {
        let mutable e = l2.front()
        while e != nil {
            sum += e.value
            e = e.next()
        }
    }
    if sum != 604 {
        panic(fmt::sprintf("sum over l = %d, want 604", sum))
    }
    let mutable next: &a::Element<integer> = any::zero()
    {
        let mutable e = l2.front()
        while e != nil {
            next = e.next()
            l2.remove(e)
            e = next
        }
    }
    a::check_list_pointers(l2, nil as [&a::Element<integer>])
}

function check_list<T: Comparable>(l: &a::List<T>, es: [any]) {
    if not a::check_list_len(l, es.length()) {
        return
    }
    let mutable i = 0
    {
        let mutable e = l.front()
        while e != nil {
            let le = e.value
            if le != es[i] {
                panic(fmt::sprintf("elt[%d].Value = %v, want %v", i, le, es[i]))
            }
            i += 1
            e = e.next()
        }
    }
}

export function test_extending() {
    let l1 = a::new<integer>()
    let l2 = a::new<integer>()
    l1.push_back(1)
    l1.push_back(2)
    l1.push_back(3)
    l2.push_back(4)
    l2.push_back(5)
    let mutable l3 = a::new<integer>()
    l3.push_back_list(l1)
    check_list(l3, [1, 2, 3])
    l3.push_back_list(l2)
    check_list(l3, [1, 2, 3, 4, 5])
    l3 = a::new<integer>()
    l3.push_front_list(l2)
    check_list(l3, [4, 5])
    l3.push_front_list(l1)
    check_list(l3, [1, 2, 3, 4, 5])
    check_list(l1, [1, 2, 3])
    check_list(l2, [4, 5])
    l3 = a::new<integer>()
    l3.push_back_list(l1)
    check_list(l3, [1, 2, 3])
    l3.push_back_list(l3)
    check_list(l3, [1, 2, 3, 1, 2, 3])
    l3 = a::new<integer>()
    l3.push_front_list(l1)
    check_list(l3, [1, 2, 3])
    l3.push_front_list(l3)
    check_list(l3, [1, 2, 3, 1, 2, 3])
    l3 = a::new<integer>()
    l1.push_back_list(l3)
    check_list(l1, [1, 2, 3])
    l1.push_front_list(l3)
    check_list(l1, [1, 2, 3])
}

export function test_remove() {
    let l = a::new<integer>()
    let e1 = l.push_back(1)
    let e2 = l.push_back(2)
    a::check_list_pointers(l, [e1, e2])
    let e = l.front()
    l.remove(e)
    a::check_list_pointers(l, [e2])
    l.remove(e)
    a::check_list_pointers(l, [e2])
}

export function test_issue4103() {
    let l1 = a::new<integer>()
    l1.push_back(1)
    l1.push_back(2)
    let l2 = a::new<integer>()
    l2.push_back(3)
    l2.push_back(4)
    let e = l1.front()
    l2.remove(e)
    {
        let n = l2.len()
        if n != 2 {
            panic(fmt::sprintf("l2.Len() = %d, want 2", n))
        }
    }
    l1.insert_before(8, e)
    {
        let n = l1.len()
        if n != 3 {
            panic(fmt::sprintf("l1.Len() = %d, want 3", n))
        }
    }
}

export function test_issue6349() {
    let l = a::new<integer>()
    l.push_back(1)
    l.push_back(2)
    let e = l.front()
    l.remove(e)
    if e.value != 1 {
        panic(fmt::sprintf("e.value = %d, want 1", e.value))
    }
    if e.next() != nil {
        panic(fmt::sprintf("e.Next() != nil"))
    }
    if e.prev() != nil {
        panic(fmt::sprintf("e.Prev() != nil"))
    }
}

export function test_move() {
    let l = a::new<integer>()
    let mutable e1 = l.push_back(1)
    let mutable e2 = l.push_back(2)
    let mutable e3 = l.push_back(3)
    let mutable e4 = l.push_back(4)
    l.move_after(e3, e3)
    a::check_list_pointers(l, [e1, e2, e3, e4])
    l.move_before(e2, e2)
    a::check_list_pointers(l, [e1, e2, e3, e4])
    l.move_after(e3, e2)
    a::check_list_pointers(l, [e1, e2, e3, e4])
    l.move_before(e2, e3)
    a::check_list_pointers(l, [e1, e2, e3, e4])
    l.move_before(e2, e4)
    a::check_list_pointers(l, [e1, e3, e2, e4])
    (e2, e3) = (e3, e2)
    l.move_before(e4, e1)
    a::check_list_pointers(l, [e4, e1, e2, e3])
    (e1, e2, e3, e4) = (e4, e1, e2, e3)
    l.move_after(e4, e1)
    a::check_list_pointers(l, [e1, e4, e2, e3])
    (e2, e3, e4) = (e4, e2, e3)
    l.move_after(e2, e3)
    a::check_list_pointers(l, [e1, e3, e2, e4])
    (e2, e3) = (e3, e2)
}

// Test PushFront, PushBack, PushFrontList, PushBackList with uninitialized a.List
export function test_zero_list() {
    let l1 = &a::List<integer>::zero()
    l1.push_front(1)
    check_list(l1, [1])
    let l2 = &a::List<integer>::zero()
    l2.push_back(1)
    check_list(l2, [1])
    let l3 = &a::List<integer>::zero()
    l3.push_front_list(l1)
    check_list(l3, [1])
    let l4 = &a::List<integer>::zero()
    l4.push_back_list(l2)
    check_list(l4, [1])
}

// Test that a list l is not modified when calling InsertBefore with a mark that is not an element of l.
export function test_insert_before_unknown_mark() {
    let mutable l: a::List<integer> = any::zero()
    l.push_back(1)
    l.push_back(2)
    l.push_back(3)
    l.insert_before(1, &a::Element<integer>::zero())
    check_list(&l, [1, 2, 3])
}

// Test that a list l is not modified when calling InsertAfter with a mark that is not an element of l.
export function test_insert_after_unknown_mark() {
    let mutable l: a::List<integer> = any::zero()
    l.push_back(1)
    l.push_back(2)
    l.push_back(3)
    l.insert_after(1, &a::Element<integer>::zero())
    check_list(&l, [1, 2, 3])
}

// Test that a list l is not modified when calling MoveAfter or MoveBefore with a mark that is not an element of l.
export function test_move_unknown_mark() {
    let mutable l1: a::List<integer> = any::zero()
    let e1 = l1.push_back(1)
    let mutable l2: a::List<integer> = any::zero()
    let e2 = l2.push_back(2)
    l1.move_after(e1, e2)
    check_list(&l1, [1])
    check_list(&l2, [2])
    l1.move_before(e1, e2)
    check_list(&l1, [1])
    check_list(&l2, [2])
}

// Test the Transform function.
export function test_transform() {
    let l1 = a::new<integer>()
    l1.push_back(1)
    l1.push_back(2)
    let l2 = a::transform(l1, strconv::itoa)
    check_list(l2, ["1", "2"])
}

function main() {
    test_list()
    test_extending()
    test_remove()
    test_issue4103()
    test_issue6349()
    test_move()
    test_zero_list()
    test_insert_before_unknown_mark()
    test_insert_after_unknown_mark()
    test_transform()
}
