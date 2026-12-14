// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis through ... parameters.

// X 0.0.1 — test/fixedbugs/issue12006.x
module foo

export function foo_n(vals: [&integer]...) -> integer {
    let mutable s: integer = 0
    for v in vals {
        s += *v
    }
    return s
}

// Append forces heap allocation and copies entries in vals to heap, therefore they escape to heap.
export function foo_nx(x: &integer, mutable vals: [&integer]...) -> integer {
    vals = vals.appending(x)
    return foo_n(vals...)
}

let mutable sink: [&integer]

export function foo_ny(x: &integer, mutable vals: [&integer]...) -> integer {
    vals = vals.appending(x)
    sink = vals
    return foo_n(vals...)
}

export function foo_nz(vals: [&integer]...) -> integer {
    sink = vals
    return foo_n(vals...)
}

export function t_foo_n() {
    {
        let mutable i = 0
        while i < 1000 {
            let mutable i: integer = 0
            let mutable j: integer = 0
            foo_n(&i, &j)
            i += 1
        }
    }
}

export function t_foo_nx() {
    {
        let mutable i = 0
        while i < 1000 {
            let mutable i: integer = 0
            let mutable j: integer = 0
            let mutable k: integer = 0
            foo_nx(&k, &i, &j)
            i += 1
        }
    }
}

export function t_foo_ny() {
    {
        let mutable i = 0
        while i < 1000 {
            let mutable i: integer = 0
            let mutable j: integer = 0
            let mutable k: integer = 0
            foo_ny(&k, &i, &j)
            i += 1
        }
    }
}

export function t_foo_nz() {
    {
        let mutable i = 0
        while i < 1000 {
            let mutable i: integer = 0
            let mutable j: integer = 0
            foo_nz(&i, &j)
            i += 1
        }
    }
}

let mutable isink: &int32

export function foo_i(args: [any]...) {
    {
        let mutable i = 0
        while i < args.length() {
            when args[i] is {
                nil => {
                    println("is nil")
                }
                int32 => {
                    println("is int32")
                }
                &int32 as x => {
                    println("is *int32")
                    isink = x
                }
                string => {
                    println("is string")
                }
            }
            i += 1
        }
    }
}

export function t_foo_i() {
    let mutable a = 1 as int32
    let b = "cat"
    let c = &a
    foo_i(a, b, c)
}

export function foo_j(args: [any]...) -> &int32 {
    {
        let mutable i = 0
        while i < args.length() {
            when args[i] is {
                nil => {
                    println("is nil")
                }
                int32 => {
                    println("is int32")
                }
                &int32 as x => {
                    println("is *int32")
                    return x
                }
                string => {
                    println("is string")
                }
            }
            i += 1
        }
    }
    return nil
}

export function t_foo_j1() {
    let mutable a = 1 as int32
    let b = "cat"
    let c = &a
    foo_j(a, b, c)
}

export function t_foo_j2() {
    let mutable a = 1 as int32
    let b = "cat"
    let c = &a
    isink = foo_j(a, b, c)
}

struct FakeSlice {
    l: integer,
    a: &[any; 4],
}

export function foo_k(args: FakeSlice) -> &int32 {
    {
        let mutable i = 0
        while i < args.l {
            when (*args.a)[i] is {
                nil => {
                    println("is nil")
                }
                int32 => {
                    println("is int32")
                }
                &int32 as x => {
                    println("is *int32")
                    return x
                }
                string => {
                    println("is string")
                }
            }
            i += 1
        }
    }
    return nil
}

export function t_foo_k2() {
    let mutable a = 1 as int32
    let b = "cat"
    let c = &a
    let fs = FakeSlice { l: 3, a: &([any; 4]) { a, b, c, nil } }
    isink = foo_k(fs)
}

export function foo_l(args: [any]) -> &int32 {
    {
        let mutable i = 0
        while i < args.length() {
            when args[i] is {
                nil => {
                    println("is nil")
                }
                int32 => {
                    println("is int32")
                }
                &int32 as x => {
                    println("is *int32")
                    return x
                }
                string => {
                    println("is string")
                }
            }
            i += 1
        }
    }
    return nil
}

export function t_foo_l2() {
    let mutable a = 1 as int32
    let b = "cat"
    let c = &a
    let s: [any] = [a, b, c]
    isink = foo_l(s)
}
