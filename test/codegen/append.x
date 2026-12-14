// asmcheck
//x:build !goexperiment.runtimefreegc
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/append.x
module codegen

export function append1(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append2(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append3(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append4(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    println(r.capacity())
    return r
}

export function append5(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    use_slice(r)
    return r
}

export function append5b(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    use_slice(r)
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append6(n: integer) -> [&integer] {
    let mutable r: [&integer] = nil
    for i in 0..<n {
        r = r.appending(&I::zero())
    }
    return r
}

export function append7(n: integer) -> [&integer] {
    let mutable r: [&integer] = nil
    for i in 0..<n {
        r = r.appending(&I::zero())
    }
    println(r.capacity())
    return r
}

export function append8(n: integer, mutable p: &[integer]) {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    *p = r
}

export function append8b(n: integer, mutable p: &[integer]) {
    let mutable r: [integer] = nil
    *p = r
    for i in 0..<n {
        r = r.appending(i)
    }
}

export function append9(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    println(r.length())
    return r
}

export function append10(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    println(r[3])
    return r
}

export function append11(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    r = r[3..<5]
    return r
}

export function append12(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    r = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append13(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    (r, r) = (nil, nil)
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append14(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    r = [3, 4, 5]
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append15(n: integer) -> [integer] {
    let mutable r = [3, 4, 5]
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append16(mutable r: [integer], n: integer) -> [integer] {
    for i in 0..<n {
        r = r.appending(i)
    }
    return r
}

export function append17(n: integer) -> [integer] {
    let mutable r: [integer] = nil
    for i in 0..<n {
        r = r.appending(i)
    }
    for (i, x) in r {
        println(i, x)
    }
    return r
}

export function append18(n: integer, mutable p: &[integer]) {
    let mutable r: [integer] = nil
    for i in 0..<n {
        *p = r
        r = r.appending(i)
    }
}

export function append19(n: integer, mutable p: [[integer]]) {
    for j in 0..<p.length() {
        let mutable r: [integer] = nil
        for i in 0..<n {
            r = r.appending(i)
        }
        p[j] = r
    }
}

export function append20(n: integer, mutable p: [[integer]]) {
    for j in 0..<p.length() {
        let mutable r: [integer] = nil
        r = r.appending(0)
        p[j] = r
    }
}

//x:noinline
function use_slice(s: [integer]) {
}
