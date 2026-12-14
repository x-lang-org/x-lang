// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue10700.dir/test.x
module main

import "./other"

export interface Imported {
    function do()
}

export struct HasAMethod {
    x: integer,
}

export function (me: &HasAMethod).do() {
    println(me.x)
}

export function in_my_code(x: &Imported, mutable y: &HasAMethod, z: &other::Exported) {
    x.do()
    x.do()
    (*x).do()
    x.dont()
    (*x).dont()
    y.do()
    y.do()
    (*y).do()
    (*y).do()
    y.dont()
    (*y).dont()
    z.do()
    z.do()
    (*z).do()
    (*z).do()
    z.dont()
    (*z).dont()
    z.secret()
    (*z).secret()
}

function main() {
}
