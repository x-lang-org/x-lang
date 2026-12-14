// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package list implements a doubly linked list.
//
// To iterate over a list (where l is a *List):
//
//	for e := l.Front(); e != nil; e = e.Next() {
//		// do something with e.Value
//	}

// Translated from go1.27.5 src/container/list/list.go
module list

// Element is an element of a linked list.
export struct Element {
    next_field: &Element,
    prev_field: &Element,
    list: &List,
    export value: any,
}

// Element.next returns the next list element or nil.
export function (mutable e: &Element).next() -> &Element {
    {
        let p = e.next_field
        if e.list != nil and p != &e.list.root {
            return p
        }
    }
    return nil
}

// Element.prev returns the previous list element or nil.
export function (mutable e: &Element).prev() -> &Element {
    {
        let p = e.prev_field
        if e.list != nil and p != &e.list.root {
            return p
        }
    }
    return nil
}

// List represents a doubly linked list.
// The zero value for List is an empty list ready to use.
export struct List {
    root: Element,
    len_field: integer,
}

// List.init initializes or clears list l.
export function (mutable l: &List).init() -> &List {
    l.root.next_field = &l.root
    l.root.prev_field = &l.root
    l.len_field = 0
    return l
}

// new returns an initialized list.
export function new() -> &List {
    return (&List {}).init()
}

// List.len returns the number of elements of list l.
// The complexity is O(1).
export function (l: &List).len() -> integer {
    return l.len_field
}

// List.front returns the first element of list l or nil if the list is empty.
export function (l: &List).front() -> &Element {
    if l.len_field == 0 {
        return nil
    }
    return l.root.next_field
}

// List.back returns the last element of list l or nil if the list is empty.
export function (l: &List).back() -> &Element {
    if l.len_field == 0 {
        return nil
    }
    return l.root.prev_field
}

// List.lazy_init lazily initializes a zero List value.
function (mutable l: &List).lazy_init() {
    if l.root.next_field == nil {
        l.init()
    }
}

// List.insert inserts e after at, increments l.len, and returns e.
function (mutable l: &List).insert(mutable e: &Element, at: &Element) -> &Element {
    e.prev_field = at
    e.next_field = at.next_field
    e.prev_field.next_field = e
    e.next_field.prev_field = e
    e.list = l
    l.len_field += 1
    return e
}

// List.insert_value is a convenience wrapper for insert(&Element{Value: v}, at).
function (mutable l: &List).insert_value(v: any, at: &Element) -> &Element {
    return l.insert(&Element { value: v }, at)
}

// List.remove_inner removes e from its list, decrements l.len
function (mutable l: &List).remove_inner(mutable e: &Element) {
    e.prev_field.next_field = e.next_field
    e.next_field.prev_field = e.prev_field
    e.next_field = nil
    e.prev_field = nil
    e.list = nil
    l.len_field -= 1
}

// List.move moves e to next to at.
function (l: &List).move(mutable e: &Element, at: &Element) {
    if e == at {
        return
    }
    e.prev_field.next_field = e.next_field
    e.next_field.prev_field = e.prev_field
    e.prev_field = at
    e.next_field = at.next_field
    e.prev_field.next_field = e
    e.next_field.prev_field = e
}

// List.remove removes e from l if e is an element of list l.
// It returns the element value e.Value.
// The element must not be nil.
export function (mutable l: &List).remove(e: &Element) -> any {
    if e.list == l {
        l.remove_inner(e)
    }
    return e.value
}

// List.push_front inserts a new element e with value v at the front of list l and returns e.
export function (mutable l: &List).push_front(v: any) -> &Element {
    l.lazy_init()
    return l.insert_value(v, &l.root)
}

// List.push_back inserts a new element e with value v at the back of list l and returns e.
export function (mutable l: &List).push_back(v: any) -> &Element {
    l.lazy_init()
    return l.insert_value(v, l.root.prev_field)
}

// List.insert_before inserts a new element e with value v immediately before mark and returns e.
// If mark is not an element of l, the list is not modified.
// The mark must not be nil.
export function (mutable l: &List).insert_before(v: any, mark: &Element) -> &Element {
    if mark.list != l {
        return nil
    }
    return l.insert_value(v, mark.prev_field)
}

// List.insert_after inserts a new element e with value v immediately after mark and returns e.
// If mark is not an element of l, the list is not modified.
// The mark must not be nil.
export function (mutable l: &List).insert_after(v: any, mark: &Element) -> &Element {
    if mark.list != l {
        return nil
    }
    return l.insert_value(v, mark)
}

// List.move_to_front moves element e to the front of list l.
// If e is not an element of l, the list is not modified.
// The element must not be nil.
export function (mutable l: &List).move_to_front(e: &Element) {
    if e.list != l or l.root.next_field == e {
        return
    }
    l.move(e, &l.root)
}

// List.move_to_back moves element e to the back of list l.
// If e is not an element of l, the list is not modified.
// The element must not be nil.
export function (mutable l: &List).move_to_back(e: &Element) {
    if e.list != l or l.root.prev_field == e {
        return
    }
    l.move(e, l.root.prev_field)
}

// List.move_before moves element e to its new position before mark.
// If e or mark is not an element of l, or e == mark, the list is not modified.
// The element and mark must not be nil.
export function (mutable l: &List).move_before(e: &Element, mark: &Element) {
    if e.list != l or e == mark or mark.list != l {
        return
    }
    l.move(e, mark.prev_field)
}

// List.move_after moves element e to its new position after mark.
// If e or mark is not an element of l, or e == mark, the list is not modified.
// The element and mark must not be nil.
export function (mutable l: &List).move_after(e: &Element, mark: &Element) {
    if e.list != l or e == mark or mark.list != l {
        return
    }
    l.move(e, mark)
}

// List.push_back_list inserts a copy of another list at the back of list l.
// The lists l and other may be the same. They must not be nil.
export function (mutable l: &List).push_back_list(mutable other: &List) {
    l.lazy_init()
    {
        let mutable i = other.len()
        let mutable e = other.front()
        while i > 0 {
            l.insert_value(e.value, l.root.prev_field)
            (i, e) = (i - 1, e.next())
        }
    }
}

// List.push_front_list inserts a copy of another list at the front of list l.
// The lists l and other may be the same. They must not be nil.
export function (mutable l: &List).push_front_list(mutable other: &List) {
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
