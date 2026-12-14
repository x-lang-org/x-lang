// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The compiler used the name "glob" as the function holding a global
// function literal, colliding with an actual function named "glob".

// X 0.0.1 — test/fixedbugs/issue16193.x
module main

function glob() {
    function() {
    }()
}

let c1 = function() {
}

let c2 = function() {
}

function main() {
    glob()
    c1()
    c2()
}
