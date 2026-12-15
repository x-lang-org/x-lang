module main

import fmt
import cmd.link.internal.ld.testdata.issue26237.b.dir as b

let mutable skyx: integer

function main() {
    skyx += b::ooo(skyx)
    if b::top(1) == 99 {
        fmt::printf("Beware the Jabberwock, my son!\n")
    }
}
