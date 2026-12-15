module html

import fmt

// This is a regression test for incorrect sorting of boundaries
// that coincide, specifically for empty select clauses.
// START f
function f() {
    let mutable ch = Channel<integer>::new()
    wait race {
        ch.receive() => {
        }
        _ => {
        }
    }
}

// https://golang.org/issue/25767
// START g
function g() {
    if false {
        fmt::printf("Hello")
    }
}
