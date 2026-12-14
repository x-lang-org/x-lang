// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test general operation using a list implementation.

// X 0.0.1 — test/ken/rob1.x
module main

export interface Item {
    function print() -> string
}

export struct ListItem {
    item: Item,
    next: &ListItem,
}

export struct List {
    head: &ListItem,
}

export function (mutable list: &List).init() {
    list.head = nil
}

export function (mutable list: &List).insert(i: Item) {
    let mutable item = &ListItem {}
    item.item = i
    item.next = list.head
    list.head = item
}

export function (list: &List).print() -> string {
    let mutable r = ""
    let mutable i = list.head
    while i != nil {
        r += i.item.print()
        i = i.next
    }
    return r
}

// Something to put in a list
export struct IntegerValue {
    val: integer,
}

export function (mutable this: &IntegerValue).init(i: integer) -> &IntegerValue {
    this.val = i
    return this
}

export function (this: &IntegerValue).print() -> string {
    return (this.val + '0') as string
}

function main() {
    let mutable list = &List {}
    list.init()
    {
        let mutable i = 0
        while i < 10 {
            let mutable integer_val = &IntegerValue {}
            integer_val.init(i)
            list.insert(integer_val)
            i = i + 1
        }
    }
    let r = list.print()
    if r != "9876543210" {
        panic(r)
    }
}
