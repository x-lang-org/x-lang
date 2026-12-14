// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41575.x
module p

export struct T1 {
    f2: T2,
}

export struct T2 {
    f1: T1,
}

type A = B

type B = C

type C = B

type D = E

type E = F

type F = F

struct G {
    h: struct { g: G },
}

type W = X

type X = Y

struct Y {
    z: Z,
}

type Z = [X; 10]

type W2 = W
