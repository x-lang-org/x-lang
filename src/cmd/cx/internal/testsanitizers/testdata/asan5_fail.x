module main

import fmt
import runtime
import unsafe

function main() {
    let mutable p_1 = new([integer; 1024 * 1000])
    p_1[0] = 10
    let mutable r = bar(&p_1[(1024 * 1000) - 1])
    fmt::printf("r value is %d", r)
}

function bar(mutable a: &integer) -> integer {
    let mutable p_1 = unsafe::add((a as unsafe::Pointer), 2 * unsafe::sizeof((1 as integer)))
    runtime::a_san_write(p_1, 8)
    *((p_1 as (&integer))) = 10
    return *((p_1 as (&integer)))
}
