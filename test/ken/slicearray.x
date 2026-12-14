// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test basic operations of slices and arrays.

// X 0.0.1 — test/ken/slicearray.x
module main

let mutable bx: [byte; 10]

let mutable by: [byte]

let mutable fx: [float; 10]

let mutable fy: [float]

let mutable lb: integer

let mutable hb: integer

let mutable t: integer

function main() {
    lb = 0
    hb = 10
    by = bx[0..]
    tstb()
    lb = 0
    hb = 10
    fy = fx[0..]
    tstf()
    lb = 0
    hb = 10
    by = bx[lb..<hb]
    tstb()
    by = bx[lb..<10]
    tstb()
    by = bx[lb..]
    tstb()
    by = bx[..<hb]
    tstb()
    by = bx[0..<hb]
    tstb()
    by = bx[0..<10]
    tstb()
    by = bx[0..]
    tstb()
    by = bx[..<10]
    tstb()
    by = bx[..]
    tstb()
    lb = 2
    hb = 10
    by = bx[lb..<hb]
    tstb()
    by = bx[lb..<10]
    tstb()
    by = bx[lb..]
    tstb()
    by = bx[2..<hb]
    tstb()
    by = bx[2..<10]
    tstb()
    by = bx[2..]
    tstb()
    lb = 0
    hb = 8
    by = bx[lb..<hb]
    tstb()
    by = bx[lb..<8]
    tstb()
    by = bx[0..<hb]
    tstb()
    by = bx[0..<8]
    tstb()
    by = bx[..<8]
    tstb()
    by = bx[..<hb]
    tstb()
    lb = 2
    hb = 8
    by = bx[lb..<hb]
    tstb()
    by = bx[lb..<8]
    tstb()
    by = bx[2..<hb]
    tstb()
    by = bx[2..<8]
    tstb()
    lb = 0
    hb = 10
    fy = fx[lb..<hb]
    tstf()
    fy = fx[lb..<10]
    tstf()
    fy = fx[lb..]
    tstf()
    fy = fx[..<hb]
    tstf()
    fy = fx[0..<hb]
    tstf()
    fy = fx[0..<10]
    tstf()
    fy = fx[0..]
    tstf()
    fy = fx[..<10]
    tstf()
    fy = fx[..]
    tstf()
    lb = 2
    hb = 10
    fy = fx[lb..<hb]
    tstf()
    fy = fx[lb..<10]
    tstf()
    fy = fx[lb..]
    tstf()
    fy = fx[2..<hb]
    tstf()
    fy = fx[2..<10]
    tstf()
    fy = fx[2..]
    tstf()
    lb = 0
    hb = 8
    fy = fx[lb..<hb]
    tstf()
    fy = fx[lb..<8]
    tstf()
    fy = fx[..<hb]
    tstf()
    fy = fx[0..<hb]
    tstf()
    fy = fx[0..<8]
    tstf()
    fy = fx[..<8]
    tstf()
    lb = 2
    hb = 8
    fy = fx[lb..<hb]
    tstf()
    fy = fx[lb..<8]
    tstf()
    fy = fx[2..<hb]
    tstf()
    fy = fx[2..<8]
    tstf()
}

function tstb() {
    t += 1
    if by.length() != hb - lb {
        println("t=", t, "lb=", lb, "hb=", hb, "len=", by.length(), "hb-lb=", hb - lb)
        panic("fail")
    }
    if by.capacity() != bx.length() - lb {
        println("t=", t, "lb=", lb, "hb=", hb, "cap=", by.capacity(), "len(bx)-lb=", bx.length() - lb)
        panic("fail")
    }
    {
        let mutable i = lb
        while i < hb {
            if bx[i] != by[i - lb] {
                println("t=", t, "lb=", lb, "hb=", hb, "bx[", i, "]=", bx[i], "by[", i - lb, "]=", by[i - lb])
                panic("fail")
            }
            i += 1
        }
    }
    by = nil
}

function tstf() {
    t += 1
    if fy.length() != hb - lb {
        println("t=", t, "lb=", lb, "hb=", hb, "len=", fy.length(), "hb-lb=", hb - lb)
        panic("fail")
    }
    if fy.capacity() != fx.length() - lb {
        println("t=", t, "lb=", lb, "hb=", hb, "cap=", fy.capacity(), "len(fx)-lb=", fx.length() - lb)
        panic("fail")
    }
    {
        let mutable i = lb
        while i < hb {
            if fx[i] != fy[i - lb] {
                println("t=", t, "lb=", lb, "hb=", hb, "fx[", i, "]=", fx[i], "fy[", i - lb, "]=", fy[i - lb])
                panic("fail")
            }
            i += 1
        }
    }
    fy = nil
}

function init() {
    {
        let mutable i = 0
        while i < bx.length() {
            bx[i] = (i + 20) as byte
            i += 1
        }
    }
    by = nil
    {
        let mutable i = 0
        while i < fx.length() {
            fx[i] = (i + 20) as float
            i += 1
        }
    }
    fy = nil
}
