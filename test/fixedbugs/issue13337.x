// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 13337: The Go compiler limited how deeply embedded types
// were searched for promoted fields and methods.

// X 0.0.1 — test/fixedbugs/issue13337.x
module s

export struct S0 {
    f: integer,
}

function (S0).m() {
}

export struct S1 {
    export s0: S0,
}

function (self_recv: S1).m() {
    self_recv.s0.m()
}

export struct S2 {
    export s1: S1,
}

function (self_recv: S2).m() {
    self_recv.s1.s0.m()
}

export struct S3 {
    export s2: S2,
}

function (self_recv: S3).m() {
    self_recv.s2.s1.s0.m()
}

export struct S4 {
    export s3: S3,
}

function (self_recv: S4).m() {
    self_recv.s3.s2.s1.s0.m()
}

export struct S5 {
    export s4: S4,
}

function (self_recv: S5).m() {
    self_recv.s4.s3.s2.s1.s0.m()
}

export struct S6 {
    export s5: S5,
}

function (self_recv: S6).m() {
    self_recv.s5.s4.s3.s2.s1.s0.m()
}

export struct S7 {
    export s6: S6,
}

function (self_recv: S7).m() {
    self_recv.s6.s5.s4.s3.s2.s1.s0.m()
}

export struct S8 {
    export s7: S7,
}

function (self_recv: S8).m() {
    self_recv.s7.s6.s5.s4.s3.s2.s1.s0.m()
}

export struct S9 {
    export s8: S8,
}

function (self_recv: S9).m() {
    self_recv.s8.s7.s6.s5.s4.s3.s2.s1.s0.m()
}

export struct S10 {
    export s9: S9,
}

function (self_recv: S10).m() {
    self_recv.s9.s8.s7.s6.s5.s4.s3.s2.s1.s0.m()
}

export struct S11 {
    export s10: S10,
}

function (self_recv: S11).m() {
    self_recv.s10.s9.s8.s7.s6.s5.s4.s3.s2.s1.s0.m()
}

export struct S12 {
    export s11: S11,
}

function (self_recv: S12).m() {
    self_recv.s11.s10.s9.s8.s7.s6.s5.s4.s3.s2.s1.s0.m()
}

export struct S13 {
    export s12: S12,
}

function (self_recv: S13).m() {
    self_recv.s12.s11.s10.s9.s8.s7.s6.s5.s4.s3.s2.s1.s0.m()
}
