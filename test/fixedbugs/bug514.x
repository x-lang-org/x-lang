// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — test/fixedbugs/bug514.x
module main

import runtime.cgo

interface Iface {
    function get() -> integer
}

struct NotInHeap {
    _incomplete: cgo::Incomplete,
    i: integer,
}

struct MyInt {
    f: &NotInHeap,
}

export function (mi: MyInt).get() -> integer {
    return mi.f.i as integer
}

struct Embed {
    my_int: &MyInt,
}

export function (self_recv: Embed).get() -> integer {
    return self_recv.my_int.get()
}

let val = 1234

let val_not_in_heap = NotInHeap { i: val }

function main() {
    let i = val
    check(i)
    let mutable mi = MyInt { f: &val_not_in_heap }
    check(mi.get())
    let mutable ifv = mi as Iface
    check(ifv.get())
    ifv = (&mi) as Iface
    check(ifv.get())
    let mutable em = Embed { my_int: &mi }
    check(em.my_int.get())
    ifv = em
    check(ifv.get())
    ifv = &em
    check(ifv.get())
}

function check(v: integer) {
    if v != val {
        panic(v)
    }
}
