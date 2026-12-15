module main

import "C" as c
import unsafe

//export FuzzMe
export function fuzz_me(mutable p_1: unsafe::Pointer, mutable sz: C::Int) {
    let mutable b = C::go_bytes(p_1, sz)
    b = b[3..]
    if ((((b.length() >= 4) and (b[0] == 'f')) and (b[1] == 'u')) and (b[2] == 'z')) and (b[3] == 'z') {
        panic("found it")
    }
}

function main() {
}
