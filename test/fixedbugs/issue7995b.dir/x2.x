// X 0.0.1 — test/fixedbugs/issue7995b.dir/x2.x
module main

import "./x1"

function main() {
    let s = x1::f(&x1::p)
    if s != "100 100\n" {
        println("BUG:", s)
    }
}
