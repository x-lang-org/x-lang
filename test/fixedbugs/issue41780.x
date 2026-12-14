// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Checks that conversion of CMP(x,-y) -> CMN(x,y) is only applied in correct context.

// X 0.0.1 — test/fixedbugs/issue41780.x
module main

struct Decimal {
    d: [byte; 8],
    dp: integer,
}

let powtab = [1, 3, 6, 9, 13, 16, 19, 23, 26]

//x:noinline
function foo(d: &Decimal) -> integer {
    let mutable exp = d.d[1] as integer
    if d.dp < 0 or (d.dp == 0 and d.d[0] < '5') {
        let mutable n: integer = 0
        if -d.dp >= powtab.length() {
            n = 27
        } else {
            n = powtab[-d.dp]
        }
        exp += n
    }
    return exp
}

function main() {
    let mutable d = Decimal {}
    d.d[0] = '1'
    if foo(&d) != 1 {
        println("FAILURE (though not the one this test was written to catch)")
    }
}
