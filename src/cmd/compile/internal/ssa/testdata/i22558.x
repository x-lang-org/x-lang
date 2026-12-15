module main

import fmt
import os

struct Big {
    pile: [int8; 768],
}

struct Thing {
    name: string,
    next: &Thing,
    self: &Thing,
    stuff: [Big],
}

function test(mutable t: &Thing, mutable u: &Thing) {
    if t.next != nil {
        return
    }
    fmt::fprintf(os::stderr, "%s\n", t.name)
    u.self = u
    t.self = t
    t.next = u
    for p in t.stuff {
        if is_foo(t, p) {
            return
        }
    }
}

//x:noinline
function is_foo(mutable t: &Thing, mutable b: Big) -> boolean {
    return true
}

function main() {
    growstack()
    let mutable t = &Thing { name: "t", self: nil, next: nil, stuff: ([Big])::with_length(1) }
    let mutable u = Thing { name: "u", self: t, next: t, stuff: ([Big])::with_length(1) }
    test(t, &u)
}

let mutable snk: string

//x:noinline
function growstack() {
    snk = fmt::sprintf("%#v,%#v,%#v", 1, true, "cat")
}
