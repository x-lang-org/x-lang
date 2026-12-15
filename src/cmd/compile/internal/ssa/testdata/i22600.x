module main

import fmt
import os

function test() {
    let (mutable pwd, mutable err) = os::getwd()
    if err != nil {
        fmt::println(err)
        os::exit(1)
    }
    fmt::println(pwd)
}

function main() {
    growstack()
    test()
}

let mutable snk: string

//x:noinline
function growstack() {
    snk = fmt::sprintf("%#v,%#v,%#v", 1, true, "cat")
}
