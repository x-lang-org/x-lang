// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the 'for range' construct ranging over functions.

// X 0.0.1 — test/range4.x
module main

let mutable gj: integer

function yield4x(yield: () -> boolean) {
    _ = yield() and yield() and yield() and yield()
}

function yield4(yield: (integer) -> boolean) {
    _ = yield(1) and yield(2) and yield(3) and yield(4)
}

function yield3(yield: (integer) -> boolean) {
    _ = yield(1) and yield(2) and yield(3)
}

function yield2(yield: (integer) -> boolean) {
    _ = yield(1) and yield(2)
}

function testfunc0() {
    let mutable j = 0
    for _ in yield4x {
        j += 1
    }
    if j != 4 {
        println("wrong count ranging over yield4x:", j)
        panic("testfunc0")
    }
    j = 0
    for _ in yield4 {
        j += 1
    }
    if j != 4 {
        println("wrong count ranging over yield4:", j)
        panic("testfunc0")
    }
}

function testfunc1() {
    let mutable bad = false
    let mutable j = 1
    for i in yield4 {
        if i != j {
            println("range var", i, "want", j)
            bad = true
        }
        j += 1
    }
    if j != 5 {
        println("wrong count ranging over f:", j)
        bad = true
    }
    if bad {
        panic("testfunc1")
    }
}

function testfunc2() {
    let mutable bad = false
    let mutable j = 1
    let mutable i: integer = 0
    for _range_k in yield4 {
        i = _range_k
        if i != j {
            println("range var", i, "want", j)
            bad = true
        }
        j += 1
    }
    if j != 5 {
        println("wrong count ranging over f:", j)
        bad = true
    }
    if i != 4 {
        println("wrong final i ranging over f:", i)
        bad = true
    }
    if bad {
        panic("testfunc2")
    }
}

function testfunc3() {
    let mutable bad = false
    let mutable j = 1
    let mutable i: integer = 0
    for _range_k in yield4 {
        i = _range_k
        if i != j {
            println("range var", i, "want", j)
            bad = true
        }
        j += 1
        if i == 2 {
            break
        }
        continue
    }
    if j != 3 {
        println("wrong count ranging over f:", j)
        bad = true
    }
    if i != 2 {
        println("wrong final i ranging over f:", i)
        bad = true
    }
    if bad {
        panic("testfunc3")
    }
}

function testfunc4() {
    let mutable bad = false
    let mutable j = 1
    let mutable i: integer = 0
    function() {
        for _range_k in yield4 {
            i = _range_k
            if i != j {
                println("range var", i, "want", j)
                bad = true
            }
            j += 1
            if i == 2 {
                return
            }
        }
    }()
    if j != 3 {
        println("wrong count ranging over f:", j)
        bad = true
    }
    if i != 2 {
        println("wrong final i ranging over f:", i)
        bad = true
    }
    if bad {
        panic("testfunc3")
    }
}

function func5() -> (integer, integer) {
    for i in yield4 {
        return (10, i)
    }
    panic("still here")
}

function testfunc5() {
    let (x, y) = func5()
    if x != 10 or y != 1 {
        println("wrong results", x, y, "want", 10, 1)
        panic("testfunc5")
    }
}

function func6() -> (integer, integer) {
    let mutable z: integer = 0
    let mutable w: integer = 0
    for i in yield4 {
        z = 10
        w = i
        return (z, w)
    }
    panic("still here")
}

function testfunc6() {
    let (x, y) = func6()
    if x != 10 or y != 1 {
        println("wrong results", x, y, "want", 10, 1)
        panic("testfunc6")
    }
}

let mutable saved: [integer]

function save(x: integer) {
    saved = saved.appending(x)
}

function printslice(s: [integer]) {
    print("[")
    for (i, x) in s {
        if i > 0 {
            print(", ")
        }
        print(x)
    }
    print("]")
}

function eqslice(s: [integer], t: [integer]) -> boolean {
    if s.length() != t.length() {
        return false
    }
    for (i, x) in s {
        if x != t[i] {
            return false
        }
    }
    return true
}

function func7() {
    defer save(-1)
    for i in yield4 {
        defer save(i)
    }
    defer save(5)
}

function checkslice(name: string, saved: [integer], want: [integer]) {
    if not eqslice(saved, want) {
        print("wrong results ")
        printslice(saved)
        print(" want ")
        printslice(want)
        print("\n")
        panic(name)
    }
}

function testfunc7() {
    saved = nil
    func7()
    let want = [5, 4, 3, 2, 1, -1]
    checkslice("testfunc7", saved, want)
}

function func8() {
    defer save(-1)
    for i in yield2 {
        for j in yield3 {
            defer save(i * 10 + j)
        }
        defer save(i)
    }
    defer save(-2)
    for i in yield4 {
        defer save(i)
    }
    defer save(-3)
}

function testfunc8() {
    saved = nil
    func8()
    let want = [-3, 4, 3, 2, 1, -2, 2, 23, 22, 21, 1, 13, 12, 11, -1]
    checkslice("testfunc8", saved, want)
}

function func9() {
    let mutable n = 0
    for _ in yield2 {
        for _ in yield3 {
            n += 1
            defer save(n)
        }
    }
}

function testfunc9() {
    saved = nil
    func9()
    let want = [6, 5, 4, 3, 2, 1]
    checkslice("testfunc9", saved, want)
}

let ncalls = 0

function getvar(p: &integer) -> &integer {
    ncalls += 1
    return p
}

function iter2(list: [integer]...) -> ((integer, integer) -> boolean) -> unit {
    return function(yield: (integer, integer) -> boolean) {
        for (i, x) in list {
            if not yield(i, x) {
                return
            }
        }
    }
}

function testcalls() {
    let mutable i: integer = 0
    let mutable v: integer = 0
    ncalls = 0
    let mutable si = 0
    let mutable sv = 0
    for (_range_k, _range_v) in iter2(1, 2) {
        *getvar(&i) = _range_k
        *getvar(&v) = _range_v
        si += i
        sv += v
    }
    if ncalls != 4 {
        println("wrong number of calls:", ncalls, "!= 4")
        panic("fail")
    }
    if si != 1 or sv != 3 {
        println("wrong sum in testcalls", si, sv)
        panic("fail")
    }
}

type Iter3YieldFunc = (integer, integer) -> boolean

function iter3(list: [integer]...) -> (Iter3YieldFunc) -> unit {
    return function(yield: Iter3YieldFunc) {
        for (k, v) in list {
            if not yield(k, v) {
                return
            }
        }
    }
}

function testcalls1() {
    let mutable ncalls = 0
    for (k, v) in iter3(1, 2, 3) {
        (_, _) = (k, v)
        ncalls += 1
    }
    if ncalls != 3 {
        println("wrong number of calls:", ncalls, "!= 3")
        panic("fail")
    }
}

function main() {
    testfunc0()
    testfunc1()
    testfunc2()
    testfunc3()
    testfunc4()
    testfunc5()
    testfunc6()
    testfunc7()
    testfunc8()
    testfunc9()
    testcalls()
    testcalls1()
}
