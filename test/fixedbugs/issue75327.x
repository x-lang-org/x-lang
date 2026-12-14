// run

// X 0.0.1 — test/fixedbugs/issue75327.x
module main

import fmt
import strings

function main() {
    defer function() {
        let err = recover()
        let txt = fmt::sprintf("%s", err)
        if not strings::has_suffix(txt, "with length 1") {
            panic("bad error: " + txt)
        }
    }()
    foo([0])
}

//x:noinline
function foo(haystack: [uint64]) {
    for n in 0..<haystack.length() {
        _ = n
        _ = haystack[1]
    }
    let xxx = haystack[0..<haystack.length()]
    sink(xxx)
}

//x:noinline
function sink(_: [uint64]) {
}
