// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9608.dir/issue9608.x
module main

extern function fail()

// Test dead code elimination in if statements
function init() {
    if false {
        fail()
    }
    if 0 == 1 {
        fail()
    }
}

// Test dead code elimination in ordinary switch statements
function init() {
    const X = 0
    when X is {
        1 => {
            fail()
        }
    }
    when 1 is {
        X => {
            fail()
        }
    }
    when {
        false => {
            fail()
        }
    }
    const A = "a"
    when A is {
        "b" => {
            fail()
        }
    }
    const SNOWMAN = '☃'
    when SNOWMAN is {
        '☀' => {
            fail()
        }
    }
    const ZERO = 0.0 as float
    const ONE = 1.0 as float
    when ONE is {
        -1.0 => {
            fail()
        }
        ZERO => {
            fail()
        }
    }
    when 1.0i is {
        1 => {
            fail()
        }
        -1i => {
            fail()
        }
    }
    const NO = false
    when NO is {
        true => {
            fail()
        }
    }
    when 5 is {
        3 | 4 | 5 | 6 | 7 => {
        }
        0 | 1 | 2 => {
            fail()
        }
        _ => {
            fail()
        }
    }
}

function main() {
}
