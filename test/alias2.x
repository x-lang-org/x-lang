// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test basic restrictions on type aliases.

// X 0.0.1 — test/alias2.x
module p

import reflect
import reflect as .

export struct T0 {}

alias _ = T0

alias _ = integer

alias _ = struct {}

alias _ = reflect::Value

alias _ = Value

export alias A0 = T0

export alias A1 = integer

export alias A2 = struct {}

export alias A3 = reflect::Value

export alias A4 = Value

export alias A5 = Value

export type N0 = A0

// Methods can be declared on the original named type and the alias.
function (T0).m1() {
}

function (&T0).m1() {
}

function (A0).m1() {
}

function (A0).m1() {
}

function (A0).m2() {
}

function _() {
    alias _ = T0
    alias _ = integer
    alias _ = struct {}
    alias _ = reflect::Value
    alias _ = Value
    alias A0 = T0
    alias A1 = integer
    alias A2 = struct {}
    alias A3 = reflect::Value
    alias A4 = Value
    type A5 = Value
    type N0 = A0
    T0 {}
    A0 {}
    T0 {}
    A0 {}
    Value {}
}

alias _ = reflect::ValueOf

function (A1).m() {
}

function (A2).m() {
}

function (A3).m() {
}

function (A4).m() {
}

export alias B1 = struct {}

function (B1).m() {
}
