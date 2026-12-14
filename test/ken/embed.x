// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test embedded fields of structs, including methods.

// X 0.0.1 — test/ken/embed.x
module main

export interface I {
    private function test1() -> integer
    private function test2() -> integer
    private function test3() -> integer
    private function test4() -> integer
    private function test5() -> integer
    private function test6() -> integer
    private function test7() -> integer
}

export struct SubpSubp {
    a7: integer,
    a: integer,
}

function (p: &SubpSubp).test7() -> integer {
    if p.a != p.a7 {
        println("SubpSubp", p, p.a7)
        panic("fail")
    }
    return p.a
}

function (p: &SubpSubp).testx() {
    println("SubpSubp", p, p.a7)
}

export struct SubpSub {
    a6: integer,
    export subp_subp: SubpSubp,
    a: integer,
}

function (self_recv: &SubpSub).test7() -> integer {
    return self_recv.subp_subp.test7()
}

function (p: &SubpSub).test6() -> integer {
    if p.a != p.a6 {
        println("SubpSub", p, p.a6)
        panic("fail")
    }
    return p.a
}

function (p: &SubpSub).testx() {
    println("SubpSub", p, p.a6)
}

export struct SubSubp {
    a5: integer,
    a: integer,
}

function (p: &SubSubp).test5() -> integer {
    if p.a != p.a5 {
        println("SubpSub", p, p.a5)
        panic("fail")
    }
    return p.a
}

export struct SubSub {
    a4: integer,
    a: integer,
}

function (p: &SubSub).test4() -> integer {
    if p.a != p.a4 {
        println("SubpSub", p, p.a4)
        panic("fail")
    }
    return p.a
}

export struct Subp {
    a3: integer,
    export subp_subp: &SubpSubp,
    export subp_sub: SubpSub,
    a: integer,
}

function (self_recv: &Subp).test6() -> integer {
    return self_recv.subp_sub.test6()
}

function (self_recv: Subp).test7() -> integer {
    return self_recv.subp_subp.test7()
}

function (p: &Subp).test3() -> integer {
    if p.a != p.a3 {
        println("SubpSub", p, p.a3)
        panic("fail")
    }
    return p.a
}

export struct Sub {
    a2: integer,
    export sub_subp: &SubSubp,
    export sub_sub: SubSub,
    a: integer,
}

function (self_recv: &Sub).test4() -> integer {
    return self_recv.sub_sub.test4()
}

function (self_recv: Sub).test5() -> integer {
    return self_recv.sub_subp.test5()
}

function (p: &Sub).test2() -> integer {
    if p.a != p.a2 {
        println("SubpSub", p, p.a2)
        panic("fail")
    }
    return p.a
}

export struct S {
    a1: integer,
    export sub: Sub,
    export subp: &Subp,
    a: integer,
}

function (self_recv: &S).test2() -> integer {
    return self_recv.sub.test2()
}

function (self_recv: S).test3() -> integer {
    return self_recv.subp.test3()
}

function (self_recv: &S).test4() -> integer {
    return self_recv.sub.sub_sub.test4()
}

function (self_recv: S).test5() -> integer {
    return self_recv.sub.sub_subp.test5()
}

function (self_recv: S).test6() -> integer {
    return self_recv.subp.subp_sub.test6()
}

function (self_recv: S).test7() -> integer {
    return self_recv.subp.subp_subp.test7()
}

function (p: &S).test1() -> integer {
    if p.a != p.a1 {
        println("SubpSub", p, p.a1)
        panic("fail")
    }
    return p.a
}

function main() {
    let mutable i: I = nil
    let mutable s: &S = nil
    s = &S {}
    s.subp = &Subp {}
    s.sub.sub_subp = &SubSubp {}
    s.subp.subp_subp = &SubpSubp {}
    s.a = 1
    s.sub.a = 2
    s.subp.a = 3
    s.sub.sub_sub.a = 4
    s.sub.sub_subp.a = 5
    s.subp.subp_sub.a = 6
    s.subp.subp_subp.a = 7
    s.a1 = 1
    s.sub.a2 = 2
    s.subp.a3 = 3
    s.sub.sub_sub.a4 = 4
    s.sub.sub_subp.a5 = 5
    s.subp.subp_sub.a6 = 6
    s.subp.subp_subp.a7 = 7
    if s.test1() != 1 {
        println("t1", 1)
        panic("fail")
    }
    if (&s.sub).test2() != 2 {
        println("t1", 2)
        panic("fail")
    }
    if s.subp.test3() != 3 {
        println("t1", 3)
        panic("fail")
    }
    if (&s.sub.sub_sub).test4() != 4 {
        println("t1", 4)
        panic("fail")
    }
    if s.sub.sub_subp.test5() != 5 {
        println("t1", 5)
        panic("fail")
    }
    if (&s.subp.subp_sub).test6() != 6 {
        println("t1", 6)
        panic("fail")
    }
    if s.subp.subp_subp.test7() != 7 {
        println("t1", 7)
        panic("fail")
    }
    if s.sub.test2() != 2 {
        println("t2", 2)
        panic("fail")
    }
    if s.sub.sub_sub.test4() != 4 {
        println("t2", 4)
        panic("fail")
    }
    if s.subp.subp_sub.test6() != 6 {
        println("t2", 6)
        panic("fail")
    }
    if s.test1() != s.a1 {
        println("t3", 1)
        panic("fail")
    }
    if s.sub.test2() != s.sub.a2 {
        println("t3", 2)
        panic("fail")
    }
    if s.subp.test3() != s.subp.a3 {
        println("t3", 3)
        panic("fail")
    }
    if s.sub.sub_sub.test4() != s.sub.sub_sub.a4 {
        println("t3", 4)
        panic("fail")
    }
    if s.sub.sub_subp.test5() != s.sub.sub_subp.a5 {
        println("t3", 5)
        panic("fail")
    }
    if s.subp.subp_sub.test6() != s.subp.subp_sub.a6 {
        println("t3", 6)
        panic("fail")
    }
    if s.subp.subp_subp.test7() != s.subp.subp_subp.a7 {
        println("t3", 7)
        panic("fail")
    }
    i = s
    s = assert_as<&S>(i)
    if s.test1() != s.a1 {
        println("t4", 1)
        panic("fail")
    }
    if s.sub.test2() != s.sub.a2 {
        println("t4", 2)
        panic("fail")
    }
    if s.subp.test3() != s.subp.a3 {
        println("t4", 3)
        panic("fail")
    }
    if s.sub.sub_sub.test4() != s.sub.sub_sub.a4 {
        println("t4", 4)
        panic("fail")
    }
    if s.sub.sub_subp.test5() != s.sub.sub_subp.a5 {
        println("t4", 5)
        panic("fail")
    }
    if s.subp.subp_sub.test6() != s.subp.subp_sub.a6 {
        println("t4", 6)
        panic("fail")
    }
    if s.subp.subp_subp.test7() != s.subp.subp_subp.a7 {
        println("t4", 7)
        panic("fail")
    }
    if i.test1() != s.test1() {
        println("t5", 1)
        panic("fail")
    }
    if i.test2() != s.sub.test2() {
        println("t5", 2)
        panic("fail")
    }
    if i.test3() != s.subp.test3() {
        println("t5", 3)
        panic("fail")
    }
    if i.test4() != s.sub.sub_sub.test4() {
        println("t5", 4)
        panic("fail")
    }
    if i.test5() != s.sub.sub_subp.test5() {
        println("t5", 5)
        panic("fail")
    }
    if i.test6() != s.subp.subp_sub.test6() {
        println("t5", 6)
        panic("fail")
    }
    if i.test7() != s.subp.subp_subp.test7() {
        println("t5", 7)
        panic("fail")
    }
}
