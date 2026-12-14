// errorcheck -lang=go1.17
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug195.x
module main

export interface I1 = I2

export type I2 = integer

export interface I3 = integer

export struct S {
    x: any,
}

export interface I4 = I4

export interface I5 extends I6 {}

export interface I6 = I5
