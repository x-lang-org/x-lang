// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that switch statements with duplicate cases are detected by the compiler.
// Does not compile.

// X 0.0.1 — test/switch5.x
module main

function f0(x: integer) {
    when x is {
        0 => {
        }
        0 => {
        }
    }
    when x is {
        0 => {
        }
        0 as integer => {
        }
    }
}

function f1(x: float32) {
    when x is {
        5 => {
        }
        5 => {
        }
        5.0 => {
        }
    }
}

function f2(s: string) {
    when s is {
        "" => {
        }
        "" => {
        }
        "abc" => {
        }
        "abc" => {
        }
    }
}

function f3(e: any) {
    when e is {
        0 => {
        }
        0 => {
        }
        0 as int64 => {
        }
        10 as float32 => {
        }
        10 as float32 => {
        }
        10 as float => {
        }
        10 as float => {
        }
    }
}

function f5(a: [integer; 1]) {
    when a is {
        ([integer; 1]) { 0 } => {
        }
        ([integer; 1]) { 0 } => {
        }
    }
}

// Ensure duplicate const bool clauses are accepted.
function f6() -> integer {
    when {
        0 == 0 => {
            return 0
        }
        1 == 1 => {
            return 1
        }
    }
    return 2
}

// Ensure duplicates in ranges are detected (issue #17517).
function f7(a: integer) {
    when a is {
        0 => {
        }
        0 | 1 => {
        }
        1 | 2 | 3 | 4 => {
        }
    }
}

// Ensure duplicates with simple literals are printed as they were
// written, not just their values. Particularly useful for characters.
function f8(r: character) {
    const X = 10
    when r is {
        33 | 33 => {
        }
        34 | '"' => {
        }
        35 | '#' as character => {
        }
        36 | 36 as character => {
        }
        37 | '$' + 1 => {
        }
        'b' => {
        }
        'a' | 'b' | 'c' | 'd' => {
        }
        X | X => {
        }
    }
}
