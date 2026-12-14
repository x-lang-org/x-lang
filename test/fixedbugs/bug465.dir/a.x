// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug465.dir/a.x
module a

export struct T {
    export a: integer,
    export b: integer,
}

export type A = [integer]

export type M = {integer: integer}

export function f1() -> integer {
    if T { a: 1, b: 2 } == T { a: 3, b: 4 } {
        return 1
    }
    return 0
}

export function f2() -> integer {
    if { 1: 2 } == nil {
        return 1
    }
    return 0
}

export function f3() -> integer {
    if nil == nil as A {
        return 1
    }
    return 0
}

export function f4() -> integer {
    {
        let a: A = []
        if a == nil {
            return 1
        }
    }
    return 0
}

export function f5() -> integer {
    for (k, v) in { 1: 2 } {
        return v - k
    }
    return 0
}

export function f6() -> integer {
    {
        let a = T { a: 1, b: 1 }
        when a == T { a: 1, b: 2 } is {
            _ => {
                return 1
            }
        }
    }
    return 0
}

export function f7() -> integer {
    {
        let mutable m = M::new()
        while m.length() < T { a: 1, b: 2 }.a {
            return 1
            m[1] = A { 1 }[0]
        }
    }
    return 0
}

export function f8() -> integer {
    {
        let a = &T { a: 1, b: 1 }
        if a != nil {
            return 1
        }
    }
    return 0
}

export function f9() -> integer {
    let mutable a: &T = nil
    {
        a = &T { a: 1, b: 1 }
        if a != nil {
            return 1
        }
    }
    return 0
}
