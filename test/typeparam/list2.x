// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package list provides a doubly linked list of some element type
// (generic form of the "container/list" package).

// X 0.0.1 — test/typeparam/list2.x
module main

import fmt
import strconv

// Element is an element of a linked list.
struct Element<T> {
    next_field: &Element<T>,
    prev_field: &Element<T>,
    list: &List<T>,
    export value: T,
}

// Element.next returns the next list element or nil.
export function (mutable e: &Element<T>).next() -> &Element<T> {
    {
        let p = e.next
        if e.list != nil and p != &e.list.root {
            return p
        }
    }
    return nil
}

// Element.prev returns the previous list element or nil.
export function (mutable e: &Element<T>).prev() -> &Element<T> {
    {
        let p = e.prev
        if e.list != nil and p != &e.list.root {
            return p
        }
    }
    return nil
}

// List represents a doubly linked list.
// The zero value for _List is an empty list ready to use.
struct List<T> {
    root: Element<T>,
    len_field: integer,
}

// List.init initializes or clears list l.
export function (mutable l: &List<T>).init() -> &List<T> {
    l.root.next = &l.root
    l.root.prev = &l.root
    l.len_field = 0
    return l
}

// New returns an initialized list.
function new<T>() -> &List<T> {
    return (&List<T> {}).init()
}

// List.len returns the number of elements of list l.
// The complexity is O(1).
export function (l: &List<_>).len() -> integer {
    return l.len_field
}

// List.front returns the first element of list l or nil if the list is empty.
export function (l: &List<T>).front() -> &Element<T> {
    if l.len_field == 0 {
        return nil
    }
    return l.root.next
}

// List.back returns the last element of list l or nil if the list is empty.
export function (l: &List<T>).back() -> &Element<T> {
    if l.len_field == 0 {
        return nil
    }
    return l.root.prev
}

// List.lazy_init lazily initializes a zero _List value.
function (mutable l: &List<_>).lazy_init() {
    if l.root.next == nil {
        l.init()
    }
}

// List.insert inserts e after at, increments l.len, and returns e.
function (mutable l: &List<T>).insert(mutable e: &Element<T>, at: &Element<T>) -> &Element<T> {
    e.prev = at
    e.next = at.next
    e.prev.next = e
    e.next.prev = e
    e.list = l
    l.len_field += 1
    return e
}

// List.insert_value is a convenience wrapper for insert(&_Element[T]{Value: v}, at).
function (mutable l: &List<T>).insert_value(v: T, at: &Element<T>) -> &Element<T> {
    return l.insert(&Element<T> { value: v }, at)
}

// List.remove_inner removes e from its list, decrements l.len, and returns e.
function (mutable l: &List<T>).remove_inner(mutable e: &Element<T>) -> &Element<T> {
    e.prev.next = e.next
    e.next.prev = e.prev
    e.next = nil
    e.prev = nil
    e.list = nil
    l.len_field -= 1
    return e
}

// List.move moves e to next to at and returns e.
function (l: &List<T>).move(mutable e: &Element<T>, at: &Element<T>) -> &Element<T> {
    if e == at {
        return e
    }
    e.prev.next = e.next
    e.next.prev = e.prev
    e.prev = at
    e.next = at.next
    e.prev.next = e
    e.next.prev = e
    return e
}

// List.remove removes e from l if e is an element of list l.
// It returns the element value e.Value.
// The element must not be nil.
export function (mutable l: &List<T>).remove(e: &Element<T>) -> T {
    if e.list == l {
        l.remove(e)
    }
    return e.value
}

// List.push_front inserts a new element e with value v at the front of list l and returns e.
export function (mutable l: &List<T>).push_front(v: T) -> &Element<T> {
    l.lazy_init()
    return l.insert_value(v, &l.root)
}

// List.push_back inserts a new element e with value v at the back of list l and returns e.
export function (mutable l: &List<T>).push_back(v: T) -> &Element<T> {
    l.lazy_init()
    return l.insert_value(v, l.root.prev)
}

// List.insert_before inserts a new element e with value v immediately before mark and returns e.
// If mark is not an element of l, the list is not modified.
// The mark must not be nil.
export function (mutable l: &List<T>).insert_before(v: T, mark: &Element<T>) -> &Element<T> {
    if mark.list != l {
        return nil
    }
    return l.insert_value(v, mark.prev)
}

// List.insert_after inserts a new element e with value v immediately after mark and returns e.
// If mark is not an element of l, the list is not modified.
// The mark must not be nil.
export function (mutable l: &List<T>).insert_after(v: T, mark: &Element<T>) -> &Element<T> {
    if mark.list != l {
        return nil
    }
    return l.insert_value(v, mark)
}

// List.move_to_front moves element e to the front of list l.
// If e is not an element of l, the list is not modified.
// The element must not be nil.
export function (mutable l: &List<T>).move_to_front(e: &Element<T>) {
    if e.list != l or l.root.next == e {
        return
    }
    l.move(e, &l.root)
}

// List.move_to_back moves element e to the back of list l.
// If e is not an element of l, the list is not modified.
// The element must not be nil.
export function (mutable l: &List<T>).move_to_back(e: &Element<T>) {
    if e.list != l or l.root.prev == e {
        return
    }
    l.move(e, l.root.prev)
}

// List.move_before moves element e to its new position before mark.
// If e or mark is not an element of l, or e == mark, the list is not modified.
// The element and mark must not be nil.
export function (mutable l: &List<T>).move_before(e: &Element<T>, mark: &Element<T>) {
    if e.list != l or e == mark or mark.list != l {
        return
    }
    l.move(e, mark.prev)
}

// List.move_after moves element e to its new position after mark.
// If e or mark is not an element of l, or e == mark, the list is not modified.
// The element and mark must not be nil.
export function (mutable l: &List<T>).move_after(e: &Element<T>, mark: &Element<T>) {
    if e.list != l or e == mark or mark.list != l {
        return
    }
    l.move(e, mark)
}

// List.push_back_list inserts a copy of an other list at the back of list l.
// The lists l and other may be the same. They must not be nil.
export function (mutable l: &List<T>).push_back_list(mutable other: &List<T>) {
    l.lazy_init()
    {
        let mutable i = other.len()
        let mutable e = other.front()
        while i > 0 {
            l.insert_value(e.value, l.root.prev)
            (i, e) = (i - 1, e.next())
        }
    }
}

// List.push_front_list inserts a copy of an other list at the front of list l.
// The lists l and other may be the same. They must not be nil.
export function (mutable l: &List<T>).push_front_list(mutable other: &List<T>) {
    l.lazy_init()
    {
        let mutable i = other.len()
        let mutable e = other.back()
        while i > 0 {
            l.insert_value(e.value, &l.root)
            (i, e) = (i - 1, e.prev())
        }
    }
}

// Transform runs a transform function on a list returning a new list.
function transform<TElem1, TElem2>(mutable lst: &List<TElem1>, f: (TElem1) -> TElem2) -> &List<TElem2> {
    let mutable ret = new<TElem2>()
    {
        let mutable p = lst.front()
        while p != nil {
            ret.push_back(f(p.value))
            p = p.next()
        }
    }
    return ret
}

function check_list_len<T>(mutable l: &List<T>, len: integer) -> boolean {
    {
        let n = l.len()
        if n != len {
            panic(fmt::sprintf("l.Len() = %d, want %d", n, len))
            return false
        }
    }
    return true
}

function check_list_pointers<T>(mutable l: &List<T>, es: [&Element<T>]) {
    let root = &l.root
    if not check_list_len(l, es.length()) {
        return
    }
    if es.length() == 0 {
        if (l.root.next != nil and l.root.next != root) or (l.root.prev != nil and l.root.prev != root) {
            panic(fmt::sprintf("l.root.next = %p, l.root.prev = %p; both should both be nil or %p", l.root.next, l.root.prev, root))
        }
        return
    }
    for (i, e) in es {
        let mutable prev = root
        let mutable prev_1 = nil as &Element<T>
        if i > 0 {
            prev = es[i - 1]
            prev_1 = prev
        }
        {
            let p = e.prev
            if p != prev {
                panic(fmt::sprintf("elt[%d](%p).prev = %p, want %p", i, e, p, prev))
            }
        }
        {
            let p = e.prev()
            if p != prev_1 {
                panic(fmt::sprintf("elt[%d](%p).Prev() = %p, want %p", i, e, p, prev_1))
            }
        }
        let mutable next = root
        let mutable next_1 = nil as &Element<T>
        if i < es.length() - 1 {
            next = es[i + 1]
            next_1 = next
        }
        {
            let n = e.next
            if n != next {
                panic(fmt::sprintf("elt[%d](%p).next = %p, want %p", i, e, n, next))
            }
        }
        {
            let n = e.next()
            if n != next_1 {
                panic(fmt::sprintf("elt[%d](%p).Next() = %p, want %p", i, e, n, next_1))
            }
        }
    }
}

export function test_list() {
    let mutable l = new<string>()
    check_list_pointers(l, [])
    let e = l.push_front("a")
    check_list_pointers(l, [e])
    l.move_to_front(e)
    check_list_pointers(l, [e])
    l.move_to_back(e)
    check_list_pointers(l, [e])
    l.remove(e)
    check_list_pointers(l, [])
    let mutable l2 = new<integer>()
    let mutable e2 = l2.push_front(2)
    let e1 = l2.push_front(1)
    let e3 = l2.push_back(3)
    let e4 = l2.push_back(600)
    check_list_pointers(l2, [e1, e2, e3, e4])
    l2.remove(e2)
    check_list_pointers(l2, [e1, e3, e4])
    l2.move_to_front(e3)
    check_list_pointers(l2, [e3, e1, e4])
    l2.move_to_front(e1)
    l2.move_to_back(e3)
    check_list_pointers(l2, [e1, e4, e3])
    l2.move_to_front(e3)
    check_list_pointers(l2, [e3, e1, e4])
    l2.move_to_front(e3)
    check_list_pointers(l2, [e3, e1, e4])
    l2.move_to_back(e3)
    check_list_pointers(l2, [e1, e4, e3])
    l2.move_to_back(e3)
    check_list_pointers(l2, [e1, e4, e3])
    e2 = l2.insert_before(2, e1)
    check_list_pointers(l2, [e2, e1, e4, e3])
    l2.remove(e2)
    e2 = l2.insert_before(2, e4)
    check_list_pointers(l2, [e1, e2, e4, e3])
    l2.remove(e2)
    e2 = l2.insert_before(2, e3)
    check_list_pointers(l2, [e1, e4, e2, e3])
    l2.remove(e2)
    e2 = l2.insert_after(2, e1)
    check_list_pointers(l2, [e1, e2, e4, e3])
    l2.remove(e2)
    e2 = l2.insert_after(2, e4)
    check_list_pointers(l2, [e1, e4, e2, e3])
    l2.remove(e2)
    e2 = l2.insert_after(2, e3)
    check_list_pointers(l2, [e1, e4, e3, e2])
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
    let mutable next: &Element<integer> = nil
    {
        let mutable e = l2.front()
        while e != nil {
            next = e.next()
            l2.remove(e)
            e = next
        }
    }
    check_list_pointers(l2, [])
}

function check_list<T: Comparable>(mutable l: &List<T>, es: [any]) {
    if not check_list_len(l, es.length()) {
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
    let mutable l1 = new<integer>()
    let mutable l2 = new<integer>()
    l1.push_back(1)
    l1.push_back(2)
    l1.push_back(3)
    l2.push_back(4)
    l2.push_back(5)
    let mutable l3 = new<integer>()
    l3.push_back_list(l1)
    check_list(l3, [1, 2, 3])
    l3.push_back_list(l2)
    check_list(l3, [1, 2, 3, 4, 5])
    l3 = new<integer>()
    l3.push_front_list(l2)
    check_list(l3, [4, 5])
    l3.push_front_list(l1)
    check_list(l3, [1, 2, 3, 4, 5])
    check_list(l1, [1, 2, 3])
    check_list(l2, [4, 5])
    l3 = new<integer>()
    l3.push_back_list(l1)
    check_list(l3, [1, 2, 3])
    l3.push_back_list(l3)
    check_list(l3, [1, 2, 3, 1, 2, 3])
    l3 = new<integer>()
    l3.push_front_list(l1)
    check_list(l3, [1, 2, 3])
    l3.push_front_list(l3)
    check_list(l3, [1, 2, 3, 1, 2, 3])
    l3 = new<integer>()
    l1.push_back_list(l3)
    check_list(l1, [1, 2, 3])
    l1.push_front_list(l3)
    check_list(l1, [1, 2, 3])
}

export function test_remove() {
    let mutable l = new<integer>()
    let e1 = l.push_back(1)
    let e2 = l.push_back(2)
    check_list_pointers(l, [e1, e2])
    let e = l.front()
    l.remove(e)
    check_list_pointers(l, [e2])
    l.remove(e)
    check_list_pointers(l, [e2])
}

export function test_issue4103() {
    let mutable l1 = new<integer>()
    l1.push_back(1)
    l1.push_back(2)
    let mutable l2 = new<integer>()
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
    let mutable l = new<integer>()
    l.push_back(1)
    l.push_back(2)
    let mutable e = l.front()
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
    let mutable l = new<integer>()
    let mutable e1 = l.push_back(1)
    let mutable e2 = l.push_back(2)
    let mutable e3 = l.push_back(3)
    let mutable e4 = l.push_back(4)
    l.move_after(e3, e3)
    check_list_pointers(l, [e1, e2, e3, e4])
    l.move_before(e2, e2)
    check_list_pointers(l, [e1, e2, e3, e4])
    l.move_after(e3, e2)
    check_list_pointers(l, [e1, e2, e3, e4])
    l.move_before(e2, e3)
    check_list_pointers(l, [e1, e2, e3, e4])
    l.move_before(e2, e4)
    check_list_pointers(l, [e1, e3, e2, e4])
    (e2, e3) = (e3, e2)
    l.move_before(e4, e1)
    check_list_pointers(l, [e4, e1, e2, e3])
    (e1, e2, e3, e4) = (e4, e1, e2, e3)
    l.move_after(e4, e1)
    check_list_pointers(l, [e1, e4, e2, e3])
    (e2, e3, e4) = (e4, e2, e3)
    l.move_after(e2, e3)
    check_list_pointers(l, [e1, e3, e2, e4])
    (e2, e3) = (e3, e2)
}

// Test PushFront, PushBack, PushFrontList, PushBackList with uninitialized _List
export function test_zero_list() {
    let mutable l1 = &List<integer> {}
    l1.push_front(1)
    check_list(l1, [1])
    let mutable l2 = &List<integer> {}
    l2.push_back(1)
    check_list(l2, [1])
    let mutable l3 = &List<integer> {}
    l3.push_front_list(l1)
    check_list(l3, [1])
    let mutable l4 = &List<integer> {}
    l4.push_back_list(l2)
    check_list(l4, [1])
}

// Test that a list l is not modified when calling InsertBefore with a mark that is not an element of l.
export function test_insert_before_unknown_mark() {
    let mutable l = List<integer> {}
    l.push_back(1)
    l.push_back(2)
    l.push_back(3)
    l.insert_before(1, &Element<integer> {})
    check_list(&l, [1, 2, 3])
}

// Test that a list l is not modified when calling InsertAfter with a mark that is not an element of l.
export function test_insert_after_unknown_mark() {
    let mutable l = List<integer> {}
    l.push_back(1)
    l.push_back(2)
    l.push_back(3)
    l.insert_after(1, &Element<integer> {})
    check_list(&l, [1, 2, 3])
}

// Test that a list l is not modified when calling MoveAfter or MoveBefore with a mark that is not an element of l.
export function test_move_unknown_mark() {
    let mutable l1 = List<integer> {}
    let e1 = l1.push_back(1)
    let mutable l2 = List<integer> {}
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
    let mutable l1 = new<integer>()
    l1.push_back(1)
    l1.push_back(2)
    let l2 = transform(l1, strconv::itoa)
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
