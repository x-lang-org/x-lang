// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4463: test builtin functions in statement context and in
// go/defer functions.

// X 0.0.1 — test/fixedbugs/issue4463.x
module p

import unsafe

export function f() {
    let a: [integer] = nil
    let c: Channel<integer> = nil
    let m: {integer: integer} = nil
    let s = struct { f: integer } {}
    a.appending(0)
    a.capacity()
    complex(1, 2)
    1i.imag()
    a.length()
    ([integer])::with_length(10)
    &integer::zero()
    1i.real()
    unsafe::alignof(a)
    unsafe::offsetof(s.f)
    unsafe::sizeof(a)
    c.close()
    a.copy_from(a)
    m.remove(0)
    panic(0)
    print("foo")
    println("bar")
    recover()
    c.close()
    a.copy_from(a)
    m.remove(0)
    panic(0)
    print("foo")
    println("bar")
    recover()
    concurrently { a.appending(0) }
    concurrently { a.capacity() }
    concurrently { complex(1, 2) }
    concurrently { 1i.imag() }
    concurrently { a.length() }
    concurrently { ([integer])::with_length(10) }
    concurrently { &integer::zero() }
    concurrently { 1i.real() }
    concurrently { unsafe::alignof(a) }
    concurrently { unsafe::offsetof(s.f) }
    concurrently { unsafe::sizeof(a) }
    concurrently { c.close() }
    concurrently { a.copy_from(a) }
    concurrently { m.remove(0) }
    concurrently { panic(0) }
    concurrently { print("foo") }
    concurrently { println("bar") }
    concurrently { recover() }
    defer a.appending(0)
    defer a.capacity()
    defer complex(1, 2)
    defer 1i.imag()
    defer a.length()
    defer ([integer])::with_length(10)
    defer &integer::zero()
    defer 1i.real()
    defer unsafe::alignof(a)
    defer unsafe::offsetof(s.f)
    defer unsafe::sizeof(a)
    defer c.close()
    defer a.copy_from(a)
    defer m.remove(0)
    defer panic(0)
    defer print("foo")
    defer println("bar")
    defer recover()
}
