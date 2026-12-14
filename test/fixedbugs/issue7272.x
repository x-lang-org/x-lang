// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7272: test builtin functions in statement context and in
// go/defer functions.

// X 0.0.1 — test/fixedbugs/issue7272.x
module p

export function f() {
    let a: [integer] = nil
    let c: Channel<integer> = nil
    let m: {integer: integer} = nil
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
    concurrently { c.close() }
    concurrently { a.copy_from(a) }
    concurrently { m.remove(0) }
    concurrently { panic(0) }
    concurrently { print("foo") }
    concurrently { println("bar") }
    concurrently { recover() }
    defer c.close()
    defer a.copy_from(a)
    defer m.remove(0)
    defer panic(0)
    defer print("foo")
    defer println("bar")
    defer recover()
}
