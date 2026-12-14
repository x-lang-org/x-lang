// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/nilptr2.x
module main

function main() {
    let mutable ok = true
    for tt in tests {
        function() {
            defer function() {
                {
                    let err = recover()
                    if err == nil {
                        println(tt.name, "did not panic")
                        ok = false
                    }
                }
            }()
            tt.fn()
        }()
    }
    if not ok {
        println("BUG")
    }
}

let mutable intp: &integer

let mutable slicep: &[byte]

let mutable a10p: &[integer; 10]

let mutable a10_mp: &[integer; 1 << 20]

let mutable structp: &Struct

let mutable bigstructp: &BigStruct

let mutable i: integer

let mutable m: &M

let mutable m1: &M1

let mutable m2: &M2

export let mutable v: any

function use(x: any) {
    v = x
}

let tests: [struct { name: string, fn: () -> unit }] = [struct { name: string, fn: () -> unit } { name: "*intp", fn: function() {
    println(*intp)
} }, struct { name: string, fn: () -> unit } { name: "&*intp", fn: function() {
    println(&(*intp))
} }, struct { name: string, fn: () -> unit } { name: "*slicep", fn: function() {
    println(*slicep)
} }, struct { name: string, fn: () -> unit } { name: "&*slicep", fn: function() {
    println(&(*slicep))
} }, struct { name: string, fn: () -> unit } { name: "(*slicep)[0]", fn: function() {
    println((*slicep)[0])
} }, struct { name: string, fn: () -> unit } { name: "&(*slicep)[0]", fn: function() {
    println(&(*slicep)[0])
} }, struct { name: string, fn: () -> unit } { name: "(*slicep)[i]", fn: function() {
    println((*slicep)[i])
} }, struct { name: string, fn: () -> unit } { name: "&(*slicep)[i]", fn: function() {
    println(&(*slicep)[i])
} }, struct { name: string, fn: () -> unit } { name: "*a10p", fn: function() {
    use(*a10p)
} }, struct { name: string, fn: () -> unit } { name: "&*a10p", fn: function() {
    println(&(*a10p))
} }, struct { name: string, fn: () -> unit } { name: "a10p[0]", fn: function() {
    println(a10p[0])
} }, struct { name: string, fn: () -> unit } { name: "&a10p[0]", fn: function() {
    println(&a10p[0])
} }, struct { name: string, fn: () -> unit } { name: "a10p[i]", fn: function() {
    println(a10p[i])
} }, struct { name: string, fn: () -> unit } { name: "&a10p[i]", fn: function() {
    println(&a10p[i])
} }, struct { name: string, fn: () -> unit } { name: "*structp", fn: function() {
    use(*structp)
} }, struct { name: string, fn: () -> unit } { name: "&*structp", fn: function() {
    println(&(*structp))
} }, struct { name: string, fn: () -> unit } { name: "structp.i", fn: function() {
    println(structp.i)
} }, struct { name: string, fn: () -> unit } { name: "&structp.i", fn: function() {
    println(&structp.i)
} }, struct { name: string, fn: () -> unit } { name: "structp.j", fn: function() {
    println(structp.j)
} }, struct { name: string, fn: () -> unit } { name: "&structp.j", fn: function() {
    println(&structp.j)
} }, struct { name: string, fn: () -> unit } { name: "structp.k", fn: function() {
    println(structp.k)
} }, struct { name: string, fn: () -> unit } { name: "&structp.k", fn: function() {
    println(&structp.k)
} }, struct { name: string, fn: () -> unit } { name: "structp.x[0]", fn: function() {
    println(structp.x[0])
} }, struct { name: string, fn: () -> unit } { name: "&structp.x[0]", fn: function() {
    println(&structp.x[0])
} }, struct { name: string, fn: () -> unit } { name: "structp.x[i]", fn: function() {
    println(structp.x[i])
} }, struct { name: string, fn: () -> unit } { name: "&structp.x[i]", fn: function() {
    println(&structp.x[i])
} }, struct { name: string, fn: () -> unit } { name: "structp.x[9]", fn: function() {
    println(structp.x[9])
} }, struct { name: string, fn: () -> unit } { name: "&structp.x[9]", fn: function() {
    println(&structp.x[9])
} }, struct { name: string, fn: () -> unit } { name: "structp.l", fn: function() {
    println(structp.l)
} }, struct { name: string, fn: () -> unit } { name: "&structp.l", fn: function() {
    println(&structp.l)
} }, struct { name: string, fn: () -> unit } { name: "*bigstructp", fn: function() {
    use(*bigstructp)
} }, struct { name: string, fn: () -> unit } { name: "&*bigstructp", fn: function() {
    println(&(*bigstructp))
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.i", fn: function() {
    println(bigstructp.i)
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.i", fn: function() {
    println(&bigstructp.i)
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.j", fn: function() {
    println(bigstructp.j)
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.j", fn: function() {
    println(&bigstructp.j)
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.k", fn: function() {
    println(bigstructp.k)
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.k", fn: function() {
    println(&bigstructp.k)
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.x[0]", fn: function() {
    println(bigstructp.x[0])
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.x[0]", fn: function() {
    println(&bigstructp.x[0])
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.x[i]", fn: function() {
    println(bigstructp.x[i])
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.x[i]", fn: function() {
    println(&bigstructp.x[i])
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.x[9]", fn: function() {
    println(bigstructp.x[9])
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.x[9]", fn: function() {
    println(&bigstructp.x[9])
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.x[100<<20]", fn: function() {
    println(bigstructp.x[100 << 20])
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.x[100<<20]", fn: function() {
    println(&bigstructp.x[100 << 20])
} }, struct { name: string, fn: () -> unit } { name: "bigstructp.l", fn: function() {
    println(bigstructp.l)
} }, struct { name: string, fn: () -> unit } { name: "&bigstructp.l", fn: function() {
    println(&bigstructp.l)
} }, struct { name: string, fn: () -> unit } { name: "m1.F()", fn: function() {
    println(m1.m.f())
} }, struct { name: string, fn: () -> unit } { name: "m1.M.F()", fn: function() {
    println(m1.m.f())
} }, struct { name: string, fn: () -> unit } { name: "m2.F()", fn: function() {
    println(m2.m.f())
} }, struct { name: string, fn: () -> unit } { name: "m2.M.F()", fn: function() {
    println(m2.m.f())
} }]

export struct Struct {
    i: integer,
    j: float,
    k: string,
    x: [integer; 10],
    l: [byte],
}

export struct BigStruct {
    i: integer,
    j: float,
    k: string,
    x: [byte; 128 << 20],
    l: [byte],
}

export struct M {}

export function (m: &M).f() -> integer {
    return 0
}

export struct M1 {
    export m: M,
}

export function (self_recv: &M1).f() -> integer {
    return self_recv.m.f()
}

export struct M2 {
    x: integer,
    export m: M,
}

export function (self_recv: &M2).f() -> integer {
    return self_recv.m.f()
}
