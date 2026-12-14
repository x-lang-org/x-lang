// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test reorderings; derived from fixedbugs/bug294.go.

// X 0.0.1 — test/reorder2.x
module main

let mutable log: string

export type TT = integer

function (t: TT).a(s: string) -> TT {
    log += "a(" + s + ")"
    return t
}

function (TT).b(s: string) -> string {
    log += "b(" + s + ")"
    return s
}

export type F = (string) -> F

function a(s: string) -> F {
    log += "a(" + s + ")"
    return a as F
}

function b(s: string) -> string {
    log += "b(" + s + ")"
    return s
}

export interface I {
    private function a(s: string) -> I
    private function b(s: string) -> string
}

export type T1 = integer

function (t: T1).a(s: string) -> I {
    log += "a(" + s + ")"
    return t
}

function (T1).b(s: string) -> string {
    log += "b(" + s + ")"
    return s
}

// f(g(), h()) where g is not inlinable but h is will have the same problem.
// As will x := g() + h() (same conditions).
// And g() <- h().
function f(x: string, y: string) {
    log += "f(" + x + ", " + y + ")"
}

//x:noinline
function ff(x: string, y: string) {
    log += "ff(" + x + ", " + y + ")"
}

function h(x: string) -> string {
    log += "h(" + x + ")"
    return x
}

//x:noinline
function g(x: string) -> string {
    log += "g(" + x + ")"
    return x
}

function main() {
    let mutable err = 0
    let t: TT = 0
    {
        a("1")("2")("3")
        if log != "a(1)a(2)a(3)" {
            println("expecting a(1)a(2)a(3) , got ", log)
            err += 1
        }
    }
    log = ""
    {
        t.a("1").a(t.b("2"))
        if log != "a(1)b(2)a(2)" {
            println("expecting a(1)b(2)a(2), got ", log)
            err += 1
        }
    }
    log = ""
    {
        a("3")(b("4"))(b("5"))
        if log != "a(3)b(4)a(4)b(5)a(5)" {
            println("expecting a(3)b(4)a(4)b(5)a(5), got ", log)
            err += 1
        }
    }
    log = ""
    let i: I = 0 as T1
    {
        i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
        if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
            println("expecting a(6)ba(7)ba(8)ba(9), got", log)
            err += 1
        }
    }
    log = ""
    {
        let s = t.a("1").b("3")
        if log != "a(1)b(3)" or s != "3" {
            println("expecting a(1)b(3) and 3, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    {
        let s = t.a("1").a(t.b("2")).b("3") + t.a("4").b("5")
        if log != "a(1)b(2)a(2)b(3)a(4)b(5)" or s != "35" {
            println("expecting a(1)b(2)a(2)b(3)a(4)b(5) and 35, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    {
        let s = t.a("4").b("5") + t.a("1").a(t.b("2")).b("3")
        if log != "a(4)b(5)a(1)b(2)a(2)b(3)" or s != "53" {
            println("expecting a(4)b(5)a(1)b(2)a(2)b(3) and 35, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    {
        ff(g("1"), g("2"))
        if log != "g(1)g(2)ff(1, 2)" {
            println("expecting g(1)g(2)ff..., got ", log)
            err += 1
        }
    }
    log = ""
    {
        ff(g("1"), h("2"))
        if log != "g(1)h(2)ff(1, 2)" {
            println("expecting g(1)h(2)ff..., got ", log)
            err += 1
        }
    }
    log = ""
    {
        ff(h("1"), g("2"))
        if log != "h(1)g(2)ff(1, 2)" {
            println("expecting h(1)g(2)ff..., got ", log)
            err += 1
        }
    }
    log = ""
    {
        ff(h("1"), h("2"))
        if log != "h(1)h(2)ff(1, 2)" {
            println("expecting h(1)h(2)ff..., got ", log)
            err += 1
        }
    }
    log = ""
    {
        let s = g("1") + g("2")
        if log != "g(1)g(2)" or s != "12" {
            println("expecting g1g2 and 12, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    {
        let s = g("1") + h("2")
        if log != "g(1)h(2)" or s != "12" {
            println("expecting g1h2 and 12, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    {
        let s = h("1") + g("2")
        if log != "h(1)g(2)" or s != "12" {
            println("expecting h1g2 and 12, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    {
        let s = h("1") + h("2")
        if log != "h(1)h(2)" or s != "12" {
            println("expecting h1h2 and 12, got ", log, " and ", s)
            err += 1
        }
    }
    log = ""
    let x = 0
    when x is {
        0 => {
            {
                a("1")("2")("3")
                if log != "a(1)a(2)a(3)" {
                    println("in switch, expecting a(1)a(2)a(3) , got ", log)
                    err += 1
                }
            }
            log = ""
            {
                t.a("1").a(t.b("2"))
                if log != "a(1)b(2)a(2)" {
                    println("in switch, expecting a(1)b(2)a(2), got ", log)
                    err += 1
                }
            }
            log = ""
            {
                a("3")(b("4"))(b("5"))
                if log != "a(3)b(4)a(4)b(5)a(5)" {
                    println("in switch, expecting a(3)b(4)a(4)b(5)a(5), got ", log)
                    err += 1
                }
            }
            log = ""
            let i: I = 0 as T1
            {
                i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
                if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
                    println("in switch, expecting a(6)ba(7)ba(8)ba(9), got", log)
                    err += 1
                }
            }
            log = ""
        }
    }
    let c = Channel<integer>::new(1)
    c.send(1)
    wait race {
        c.send(0) => {
        }
        c.send(1) => {
        }
        c.receive() => {
            {
                a("1")("2")("3")
                if log != "a(1)a(2)a(3)" {
                    println("in select1, expecting a(1)a(2)a(3) , got ", log)
                    err += 1
                }
            }
            log = ""
            {
                t.a("1").a(t.b("2"))
                if log != "a(1)b(2)a(2)" {
                    println("in select1, expecting a(1)b(2)a(2), got ", log)
                    err += 1
                }
            }
            log = ""
            {
                a("3")(b("4"))(b("5"))
                if log != "a(3)b(4)a(4)b(5)a(5)" {
                    println("in select1, expecting a(3)b(4)a(4)b(5)a(5), got ", log)
                    err += 1
                }
            }
            log = ""
            let i: I = 0 as T1
            {
                i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
                if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
                    println("in select1, expecting a(6)ba(7)ba(8)ba(9), got", log)
                    err += 1
                }
            }
            log = ""
        }
    }
    c.send(1)
    wait race {
        c.receive() => {
            {
                a("1")("2")("3")
                if log != "a(1)a(2)a(3)" {
                    println("in select2, expecting a(1)a(2)a(3) , got ", log)
                    err += 1
                }
            }
            log = ""
            {
                t.a("1").a(t.b("2"))
                if log != "a(1)b(2)a(2)" {
                    println("in select2, expecting a(1)b(2)a(2), got ", log)
                    err += 1
                }
            }
            log = ""
            {
                a("3")(b("4"))(b("5"))
                if log != "a(3)b(4)a(4)b(5)a(5)" {
                    println("in select2, expecting a(3)b(4)a(4)b(5)a(5), got ", log)
                    err += 1
                }
            }
            log = ""
            let i: I = 0 as T1
            {
                i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
                if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
                    println("in select2, expecting a(6)ba(7)ba(8)ba(9), got", log)
                    err += 1
                }
            }
            log = ""
        }
    }
    c.send(1)
    wait race {
        _ => {
        }
        c.send(1) => {
        }
        c.receive() => {
            {
                a("1")("2")("3")
                if log != "a(1)a(2)a(3)" {
                    println("in select3, expecting a(1)a(2)a(3) , got ", log)
                    err += 1
                }
            }
            log = ""
            {
                t.a("1").a(t.b("2"))
                if log != "a(1)b(2)a(2)" {
                    println("in select3, expecting a(1)b(2)a(2), got ", log)
                    err += 1
                }
            }
            log = ""
            {
                a("3")(b("4"))(b("5"))
                if log != "a(3)b(4)a(4)b(5)a(5)" {
                    println("in select3, expecting a(3)b(4)a(4)b(5)a(5), got ", log)
                    err += 1
                }
            }
            log = ""
            let i: I = 0 as T1
            {
                i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
                if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
                    println("in select3, expecting a(6)ba(7)ba(8)ba(9), got", log)
                    err += 1
                }
            }
            log = ""
        }
    }
    c.send(1)
    wait race {
        _ => {
        }
        c.receive() => {
            {
                a("1")("2")("3")
                if log != "a(1)a(2)a(3)" {
                    println("in select4, expecting a(1)a(2)a(3) , got ", log)
                    err += 1
                }
            }
            log = ""
            {
                t.a("1").a(t.b("2"))
                if log != "a(1)b(2)a(2)" {
                    println("in select4, expecting a(1)b(2)a(2), got ", log)
                    err += 1
                }
            }
            log = ""
            {
                a("3")(b("4"))(b("5"))
                if log != "a(3)b(4)a(4)b(5)a(5)" {
                    println("in select4, expecting a(3)b(4)a(4)b(5)a(5), got ", log)
                    err += 1
                }
            }
            log = ""
            let i: I = 0 as T1
            {
                i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
                if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
                    println("in select4, expecting a(6)ba(7)ba(8)ba(9), got", log)
                    err += 1
                }
            }
            log = ""
        }
    }
    wait race {
        c.receive() => {
        }
        c.receive() => {
        }
        _ => {
            {
                a("1")("2")("3")
                if log != "a(1)a(2)a(3)" {
                    println("in select5, expecting a(1)a(2)a(3) , got ", log)
                    err += 1
                }
            }
            log = ""
            {
                t.a("1").a(t.b("2"))
                if log != "a(1)b(2)a(2)" {
                    println("in select5, expecting a(1)b(2)a(2), got ", log)
                    err += 1
                }
            }
            log = ""
            {
                a("3")(b("4"))(b("5"))
                if log != "a(3)b(4)a(4)b(5)a(5)" {
                    println("in select5, expecting a(3)b(4)a(4)b(5)a(5), got ", log)
                    err += 1
                }
            }
            log = ""
            let i: I = 0 as T1
            {
                i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
                if log != "a(6)b(7)a(7)b(8)a(8)b(9)a(9)" {
                    println("in select5, expecting a(6)ba(7)ba(8)ba(9), got", log)
                    err += 1
                }
            }
            log = ""
        }
    }
    if err > 0 {
        panic("fail")
    }
}
