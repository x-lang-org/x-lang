// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23837.x
module main

//x:noinline
function f(p: &struct {}, q: &struct {}) -> boolean {
    return *p == *q
}

export struct T {
    x: struct {},
    y: integer,
}

//x:noinline
function g(p: &T, q: &T) -> boolean {
    return p.x == q.x
}

//x:noinline
function h(p: () -> struct {}, q: () -> struct {}) -> boolean {
    return p() == q()
}

function fi(p: &struct {}, q: &struct {}) -> boolean {
    return *p == *q
}

function gi(p: &T, q: &T) -> boolean {
    return p.x == q.x
}

function hi(p: () -> struct {}, q: () -> struct {}) -> boolean {
    return p() == q()
}

function main() {
    should_panic(function() {
        f(nil, nil)
    })
    should_panic(function() {
        g(nil, nil)
    })
    should_panic(function() {
        h(nil, nil)
    })
    should_panic(function() {
        fi(nil, nil)
    })
    should_panic(function() {
        gi(nil, nil)
    })
    should_panic(function() {
        hi(nil, nil)
    })
    let mutable n = 0
    let inc = function() -> struct {} {
        n += 1
        return struct {}
    }
    h(inc, inc)
    if n != 2 {
        panic("inc not called")
    }
    hi(inc, inc)
    if n != 4 {
        panic("inc not called")
    }
}

function should_panic(x: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
    }()
    x()
}
