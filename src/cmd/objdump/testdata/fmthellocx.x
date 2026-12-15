module main

import fmt
import "C" as c

function main() {
    println("hello, world")
    if flag {
        println("bad line")
        loop {
        }
    }
}

//x:noinline
export function println(mutable s: string) {
    fmt::println(s)
}

let mutable flag: boolean
