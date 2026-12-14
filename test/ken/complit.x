// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test composite literals.

// X 0.0.1 — test/ken/complit.x
module main

export type M = {integer: integer}

export struct S {
    a: integer,
    b: integer,
    c: integer,
}

export struct SS {
    aa: S,
    bb: S,
    cc: S,
}

export struct SA {
    a: [integer; 3],
    b: [integer; 3],
    c: [integer; 3],
}

export struct SC {
    a: [integer],
    b: [integer],
    c: [integer],
}

export struct SM {
    a: M,
    b: M,
    c: M,
}

function main() {
    test("s.a", s.a)
    test("s.b", s.b)
    test("s.c", s.c)
    test("ss.aa.a", ss.aa.a)
    test("ss.aa.b", ss.aa.b)
    test("ss.aa.c", ss.aa.c)
    test("ss.bb.a", ss.bb.a)
    test("ss.bb.b", ss.bb.b)
    test("ss.bb.c", ss.bb.c)
    test("ss.cc.a", ss.cc.a)
    test("ss.cc.b", ss.cc.b)
    test("ss.cc.c", ss.cc.c)
    {
        let mutable i = 0
        while i < 3 {
            test("a[i]", a[i])
            test("c[i]", c[i])
            test("m[i]", m[i])
            test("as[i].a", as[i].a)
            test("as[i].b", as[i].b)
            test("as[i].c", as[i].c)
            test("cs[i].a", cs[i].a)
            test("cs[i].b", cs[i].b)
            test("cs[i].c", cs[i].c)
            test("ms[i].a", ms[i].a)
            test("ms[i].b", ms[i].b)
            test("ms[i].c", ms[i].c)
            test("sa.a[i]", sa.a[i])
            test("sa.b[i]", sa.b[i])
            test("sa.c[i]", sa.c[i])
            test("sc.a[i]", sc.a[i])
            test("sc.b[i]", sc.b[i])
            test("sc.c[i]", sc.c[i])
            test("sm.a[i]", sm.a[i])
            test("sm.b[i]", sm.b[i])
            test("sm.c[i]", sm.c[i])
            {
                let mutable j = 0
                while j < 3 {
                    test("aa[i][j]", aa[i][j])
                    test("ac[i][j]", ac[i][j])
                    test("am[i][j]", am[i][j])
                    test("ca[i][j]", ca[i][j])
                    test("cc[i][j]", cc[i][j])
                    test("cm[i][j]", cm[i][j])
                    test("ma[i][j]", ma[i][j])
                    test("mc[i][j]", mc[i][j])
                    test("mm[i][j]", mm[i][j])
                    j += 1
                }
            }
            i += 1
        }
    }
}

let ref = 0

function test(xs: string, x: integer) {
    if ref >= answers.length() {
        println(xs, x)
        return
    }
    if x != answers[ref] {
        println(xs, "is", x, "should be", answers[ref])
    }
    ref += 1
}

let a = ([integer; 3]) { 1001, 1002, 1003 }

let s = S { a: 1101, b: 1102, c: 1103 }

let c = [1201, 1202, 1203]

let m = { 0: 1301, 1: 1302, 2: 1303 }

let aa = ([[integer; 3]; 3]) { ([integer; 3]) { 2001, 2002, 2003 }, ([integer; 3]) { 2004, 2005, 2006 }, ([integer; 3]) { 2007, 2008, 2009 } }

let as = ([S; 3]) { S { a: 2101, b: 2102, c: 2103 }, S { a: 2104, b: 2105, c: 2106 }, S { a: 2107, b: 2108, c: 2109 } }

let ac = ([[integer]; 3]) { [2201, 2202, 2203], [2204, 2205, 2206], [2207, 2208, 2209] }

let am = ([M; 3]) { { 0: 2301, 1: 2302, 2: 2303 }, { 0: 2304, 1: 2305, 2: 2306 }, { 0: 2307, 1: 2308, 2: 2309 } }

let sa = SA { a: ([integer; 3]) { 3001, 3002, 3003 }, b: ([integer; 3]) { 3004, 3005, 3006 }, c: ([integer; 3]) { 3007, 3008, 3009 } }

let ss = SS { aa: S { a: 3101, b: 3102, c: 3103 }, bb: S { a: 3104, b: 3105, c: 3106 }, cc: S { a: 3107, b: 3108, c: 3109 } }

let sc = SC { a: [3201, 3202, 3203], b: [3204, 3205, 3206], c: [3207, 3208, 3209] }

let sm = SM { a: { 0: 3301, 1: 3302, 2: 3303 }, b: { 0: 3304, 1: 3305, 2: 3306 }, c: { 0: 3307, 1: 3308, 2: 3309 } }

let ca: [[integer; 3]] = [([integer; 3]) { 4001, 4002, 4003 }, ([integer; 3]) { 4004, 4005, 4006 }, ([integer; 3]) { 4007, 4008, 4009 }]

let cs: [S] = [S { a: 4101, b: 4102, c: 4103 }, S { a: 4104, b: 4105, c: 4106 }, S { a: 4107, b: 4108, c: 4109 }]

let cc: [[integer]] = [[4201, 4202, 4203], [4204, 4205, 4206], [4207, 4208, 4209]]

let cm: [M] = [{ 0: 4301, 1: 4302, 2: 4303 }, { 0: 4304, 1: 4305, 2: 4306 }, { 0: 4307, 1: 4308, 2: 4309 }]

let ma = {
    0: ([integer; 3]) { 5001, 5002, 5003 },
    1: ([integer; 3]) { 5004, 5005, 5006 },
    2: ([integer; 3]) { 5007, 5008, 5009 },
}

let ms = {
    0: S { a: 5101, b: 5102, c: 5103 },
    1: S { a: 5104, b: 5105, c: 5106 },
    2: S { a: 5107, b: 5108, c: 5109 },
}

let mc = { 0: [5201, 5202, 5203], 1: [5204, 5205, 5206], 2: [5207, 5208, 5209] }

let mm = {
    0: { 0: 5301, 1: 5302, 2: 5303 },
    1: { 0: 5304, 1: 5305, 2: 5306 },
    2: { 0: 5307, 1: 5308, 2: 5309 },
}

let answers = ([integer; 156]) { 1101, 1102, 1103, 3101, 3102, 3103, 3104, 3105, 3106, 3107, 3108, 3109, 1001, 1201, 1301, 2101, 2102, 2103, 4101, 4102, 4103, 5101, 5102, 5103, 3001, 3004, 3007, 3201, 3204, 3207, 3301, 3304, 3307, 2001, 2201, 2301, 4001, 4201, 4301, 5001, 5201, 5301, 2002, 2202, 2302, 4002, 4202, 4302, 5002, 5202, 5302, 2003, 2203, 2303, 4003, 4203, 4303, 5003, 5203, 5303, 1002, 1202, 1302, 2104, 2105, 2106, 4104, 4105, 4106, 5104, 5105, 5106, 3002, 3005, 3008, 3202, 3205, 3208, 3302, 3305, 3308, 2004, 2204, 2304, 4004, 4204, 4304, 5004, 5204, 5304, 2005, 2205, 2305, 4005, 4205, 4305, 5005, 5205, 5305, 2006, 2206, 2306, 4006, 4206, 4306, 5006, 5206, 5306, 1003, 1203, 1303, 2107, 2108, 2109, 4107, 4108, 4109, 5107, 5108, 5109, 3003, 3006, 3009, 3203, 3206, 3209, 3303, 3306, 3309, 2007, 2207, 2307, 4007, 4207, 4307, 5007, 5207, 5307, 2008, 2208, 2308, 4008, 4208, 4308, 5008, 5208, 5308, 2009, 2209, 2309, 4009, 4209, 4309, 5009, 5209, 5309 }
