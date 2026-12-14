// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test shift.

// X 0.0.1 — test/ken/shift.x
module main

let mutable ians: [integer; 18]

let mutable uans: [uint; 18]

let mutable pass: string

function testi(i: integer, t1: integer, t2: integer, t3: integer) {
    let n = (t1 * 3 + t2) * 2 + t3
    if i != ians[n] {
        print("itest ", t1, t2, t3, pass, " is ", i, " sb ", ians[n], "\n")
    }
}

function index(t1: integer, t2: integer, t3: integer) -> integer {
    return (t1 * 3 + t2) * 2 + t3
}

function testu(u: uint, t1: integer, t2: integer, t3: integer) {
    let n = index(t1, t2, t3)
    if u != uans[n] {
        print("utest ", t1, t2, t3, pass, " is ", u, " sb ", uans[n], "\n")
    }
}

function main() {
    let mutable i: integer = 0
    let mutable u: uint = 0
    let mutable c: uint = 0
    pass = "con"
    testi((1234 as integer) << 0, 0, 0, 0)
    testi((1234 as integer) >> 0, 0, 0, 1)
    testi((1234 as integer) << 5, 0, 1, 0)
    testi((1234 as integer) >> 5, 0, 1, 1)
    testi(((-1234) as integer) << 0, 1, 0, 0)
    testi(((-1234) as integer) >> 0, 1, 0, 1)
    testi(((-1234) as integer) << 5, 1, 1, 0)
    testi(((-1234) as integer) >> 5, 1, 1, 1)
    testu((5678 as uint) << 0, 2, 0, 0)
    testu((5678 as uint) >> 0, 2, 0, 1)
    testu((5678 as uint) << 5, 2, 1, 0)
    testu((5678 as uint) >> 5, 2, 1, 1)
    pass = "var"
    {
        let mutable t1 = 0
        while t1 < 3 {
            {
                let mutable t2 = 0
                while t2 < 3 {
                    {
                        let mutable t3 = 0
                        while t3 < 2 {
                            when t1 is {
                                0 => {
                                    i = 1234
                                }
                                1 => {
                                    i = -1234
                                }
                                2 => {
                                    u = 5678
                                }
                            }
                            when t2 is {
                                0 => {
                                    c = 0
                                }
                                1 => {
                                    c = 5
                                }
                                2 => {
                                    c = 1025
                                }
                            }
                            when t3 is {
                                0 => {
                                    i <<= c
                                    u <<= c
                                }
                                1 => {
                                    i >>= c
                                    u >>= c
                                }
                            }
                            when t1 is {
                                0 => {
                                    testi(i, t1, t2, t3)
                                }
                                1 => {
                                    testi(i, t1, t2, t3)
                                }
                                2 => {
                                    testu(u, t1, t2, t3)
                                }
                            }
                            t3 += 1
                        }
                    }
                    t2 += 1
                }
            }
            t1 += 1
        }
    }
}

function init() {
    ians[index(0, 0, 0)] = 1234
    ians[index(0, 0, 1)] = 1234
    ians[index(0, 1, 0)] = 39488
    ians[index(0, 1, 1)] = 38
    ians[index(0, 2, 0)] = 0
    ians[index(0, 2, 1)] = 0
    ians[index(1, 0, 0)] = -1234
    ians[index(1, 0, 1)] = -1234
    ians[index(1, 1, 0)] = -39488
    ians[index(1, 1, 1)] = -39
    ians[index(1, 2, 0)] = 0
    ians[index(1, 2, 1)] = -1
    uans[index(2, 0, 0)] = 5678
    uans[index(2, 0, 1)] = 5678
    uans[index(2, 1, 0)] = 181696
    uans[index(2, 1, 1)] = 177
    uans[index(2, 2, 0)] = 0
    uans[index(2, 2, 1)] = 0
}
