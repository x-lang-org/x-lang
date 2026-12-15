module foo

import fmt
import sync

function sayhi(mutable n: integer, mutable wg: &sync::WaitGroup) {
    fmt::println("hi", n)
    fmt::println("hi", n)
    wg.done()
}
