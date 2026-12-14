// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/listimp2.dir/a.x
module a

import fmt

// Element is an element of a linked list.
export struct Element<T> {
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
// The zero value for List is an empty list ready to use.
export struct List<T> {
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

// new returns an initialized list.
export function new<T>() -> &List<T> {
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

// List.lazy_init lazily initializes a zero List value.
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

// List.insert_value is a convenience wrapper for insert(&Element[T]{Value: v}, at).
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

// transform runs a transform function on a list returning a new list.
export function transform<TElem1, TElem2>(mutable lst: &List<TElem1>, f: (TElem1) -> TElem2) -> &List<TElem2> {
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

export function check_list_len<T>(mutable l: &List<T>, len: integer) -> boolean {
    {
        let n = l.len()
        if n != len {
            panic(fmt::sprintf("l.Len() = %d, want %d", n, len))
            return false
        }
    }
    return true
}

export function check_list_pointers<T>(mutable l: &List<T>, es: [&Element<T>]) {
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
