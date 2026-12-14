// X 0.0.1 — test/fixedbugs/issue4326.dir/q2.x
module main

import "./q1"

function main() {
    let mutable x = 1
    let y = q1::deref(&x)
    if y != 1 {
        panic("y != 1")
    }
}
