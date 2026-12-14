// errorcheck -+ -p=runtime
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test go:nowritebarrier and related directives.
// This must appear to be in package runtime so the compiler
// recognizes "systemstack".

// X 0.0.1 — test/nowritebarrier.x
module runtime

struct T {
    f: &T,
}

let mutable x: T

let mutable y: &T

//x:nowritebarrier
function a1() {
    x.f = y
    a2()
}

//x:noinline
function a2() {
    x.f = y
}

//x:nowritebarrierrec
function b1() {
    b2()
}

//x:noinline
function b2() {
    x.f = y
}

//x:nowritebarrierrec
function c1() {
    c2()
}

//x:yeswritebarrierrec
function c2() {
    c3()
}

function c3() {
    x.f = y
    c4()
}

//x:nowritebarrierrec
function c4() {
    c2()
}

//x:nowritebarrierrec
function d1() {
    d2()
}

function d2() {
    d3()
}

//x:noinline
function d3() {
    x.f = y
    d4()
}

//x:yeswritebarrierrec
function d4() {
    d2()
}

//x:noinline
function systemstack(_: () -> unit) {
}

//x:nowritebarrierrec
function e1() {
    systemstack(e2)
    systemstack(function() {
        x.f = y
    })
}

function e2() {
    x.f = y
}
