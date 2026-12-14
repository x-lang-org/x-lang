// run
//x:build linux || darwin
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is an optimization check. We want to make sure that we compare
// string lengths, and other scalar fields, before checking string
// contents.  There's no way to verify this in the language, and
// codegen tests in test/codegen can't really detect ordering
// optimizations like this. Instead, we generate invalid strings with
// bad backing store pointers but nonzero length, so we can check that
// the backing store never gets compared.
//
// We use two different bad strings so that pointer comparisons of
// backing store pointers fail.

// X 0.0.1 — test/fixedbugs/issue8606b.x
module main

import fmt
import reflect
import syscall
import unsafe

export struct SI {
    s: string,
    i: integer,
}

export struct SS {
    s: string,
    t: string,
}

function main() {
    let mutable bad1 = "foo"
    let mutable bad2 = "foo"
    let p = syscall::getpagesize()
    let (mutable b, mutable err) = syscall::mmap(-1, 0, p, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        panic(err)
    }
    err = syscall::mprotect(b, syscall::PROT_NONE)
    if err != nil {
        panic(err)
    }
    ((&bad1) as unsafe::Pointer as &reflect::StringHeader).data = (&b[0]) as unsafe::Pointer as uintptr
    ((&bad2) as unsafe::Pointer as &reflect::StringHeader).data = (&b[1]) as unsafe::Pointer as uintptr
    for test in [struct { a: any, b: any } { a: SI { s: bad1, i: 1 }, b: SI { s: bad2, i: 2 } }, struct { a: any, b: any } { a: SS { s: bad1, t: "a" }, b: SS { s: bad2, t: "aa" } }, struct { a: any, b: any } { a: SS { s: "a", t: bad1 }, b: SS { s: "b", t: bad2 } }] {
        if test.a == test.b {
            panic(fmt::sprintf("values %#v and %#v should not be equal", test.a, test.b))
        }
    }
}
