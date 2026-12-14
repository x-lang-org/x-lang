// run

// X 0.0.1 — test/fixedbugs/issue7083.x
module main

import runtime.debug

function f(mutable m: {integer: &string}, i: integer) {
    let mutable s = ""
    m[i] = &s
}

function main() {
    debug::set_gc_percent(0)
    let m = ({integer: &string})::new()
    {
        let mutable i = 0
        while i < 40 {
            f(m, i)
            if (*m[i]).length() != 0 {
                println("bad length", i, m[i], (*m[i]).length())
                panic("bad length")
            }
            i += 1
        }
    }
}
