module main

import fmt

function main() {
    let mutable a = 0
    a += 1
    let mutable b = 0
    f1(a, b)
}

function f1(mutable a: integer, mutable b: integer) {
    fmt::printf("%d %d\n", a, b)
}
