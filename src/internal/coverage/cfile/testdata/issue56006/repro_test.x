module main

import testing

export function test_something(mutable t: &testing::T) {
    concurrently { infloop() }
    println(blah(1) + blah(0))
}
