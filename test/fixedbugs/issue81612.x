// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The stack-allocated slice backing store optimization must not kick in
// when the address of a field of a slice element escapes. &s[i].f points
// into s's backing store just like &s[i] does, so the backing store has
// to be moved to the heap.

// X 0.0.1 — test/fixedbugs/issue81612.x
module main

struct Def {
    export id: int64,
}

//x:noinline
function resolve() -> &int64 {
    let defs: [Def] = [Def { id: 77 }]
    let mutable matches: [Def] = nil
    for d in defs {
        matches = matches.appending(d)
    }
    when matches.length() is {
        1 => {
            return &matches[0].id
        }
        _ => {
            let mutable candidates = ([int64])::with_capacity(matches.length())
            for m in matches {
                candidates = candidates.appending(m.id)
            }
            return &candidates[0]
        }
    }
}

let mutable sink: int64

let mutable escaped: [Def]

// resolve_no_range reaches the same bug without ranging over the slice:
// here the exclusive->nonexclusive transition is the assignment to
// escaped, which is on a different path than the &matches[0].ID.
//x:noinline
function resolve_no_range(n: integer) -> &int64 {
    let mutable matches: [Def] = nil
    for i in 0..<n {
        matches = matches.appending(Def { id: (77 + i) as int64 })
    }
    if matches.length() == 1 {
        return &matches[0].id
    }
    escaped = matches
    return &sink
}

struct Elem {
    a: [int64; 4],
}

let mutable escaped_elems: [Elem]

// resolve_via_slice_arr reaches the same bug through a slice of an array
// field: &t[0].a[:][0] points into t's backing store just as &t[0].a[0]
// does, because the OSLICEARR shares storage with the array.
//x:noinline
function resolve_via_slice_arr(n: integer) -> &int64 {
    let mutable t: [Elem] = nil
    for i in 0..<n {
        t = t.appending(Elem { a: ([int64; 4]) { (77 + i) as int64 } })
    }
    if t.length() == 1 {
        return &t[0].a[..][0]
    }
    escaped_elems = t
    return &sink
}

// clobber overwrites the stack frames below main's.
//x:noinline
function clobber(n: integer) {
    let mutable buf: [int64; 256] = ([int64; 256])::zero()
    for i in 0..<buf.length() {
        buf[i] = 0xdeadbeef
    }
    if n > 0 {
        clobber(n - 1)
    }
    sink = buf[n & 255]
}

function main() {
    let mutable p = resolve()
    if *p != 77 {
        println("resolve: before clobber:", *p)
        panic("wrong value")
    }
    clobber(4)
    if *p != 77 {
        println("resolve: after clobber:", *p)
        panic("value destroyed by unrelated stack traffic")
    }
    p = resolve_no_range(1)
    if *p != 77 {
        println("resolveNoRange: before clobber:", *p)
        panic("wrong value")
    }
    clobber(4)
    if *p != 77 {
        println("resolveNoRange: after clobber:", *p)
        panic("value destroyed by unrelated stack traffic")
    }
    p = resolve_via_slice_arr(1)
    if *p != 77 {
        println("resolveViaSliceArr: before clobber:", *p)
        panic("wrong value")
    }
    clobber(4)
    if *p != 77 {
        println("resolveViaSliceArr: after clobber:", *p)
        panic("value destroyed by unrelated stack traffic")
    }
}
