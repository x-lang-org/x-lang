// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4654.
// Check error for conversion and 'not used' in defer/go.

// X 0.0.1 — test/fixedbugs/issue4654.x
module p

import unsafe

function f() {
    defer 0 as integer
    concurrently { "abc" as [byte] as string }
    let c: complex64 = 0.0
    let f: float = 0.0
    let t = struct { export x: integer } {}
    let x: [integer] = nil
    defer x.appending(1)
    defer x.capacity()
    defer complex(1, 2)
    defer complex(f, 1)
    defer 1i.imag()
    defer c.imag()
    defer x.length()
    defer ([integer])::with_length(1)
    defer Channel<boolean>::new()
    defer ({string: integer})::new()
    defer &integer::zero()
    defer 1i.real()
    defer c.real()
    defer x.appending(1)
    defer x.appending(1)
    defer unsafe::alignof(t.x)
    defer unsafe::offsetof(t.x)
    defer unsafe::sizeof(t)
    defer x.copy_from(x)
    let m = ({integer: integer})::new()
    defer m.remove(1)
    defer panic(1)
    defer print(1)
    defer println(1)
    defer recover()
    0 as integer
    "abc" as [byte] as string
    x.appending(1)
    x.capacity()
    complex(1, 2)
    complex(f, 1)
    1i.imag()
    c.imag()
    x.length()
    ([integer])::with_length(1)
    Channel<boolean>::new()
    ({string: integer})::new()
    &integer::zero()
    1i.real()
    c.real()
    x.appending(1)
    x.appending(1)
    unsafe::alignof(t.x)
    unsafe::offsetof(t.x)
    unsafe::sizeof(t)
}
