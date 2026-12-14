// errorcheck -0 -l -d=defer
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// check that open-coded defers are used in expected situations

// X 0.0.1 — test/defererrcheck.x
module main

import fmt

let glob = 3

function f1() {
    {
        let mutable i = 0
        while i < 10 {
            fmt::println("loop")
            i += 1
        }
    }
    defer function() {
        fmt::println("defer")
    }()
}

function f2() {
    loop {
        defer function() {
            fmt::println("defer1")
        }()
        if glob > 2 {
            break
        }
    }
    defer function() {
        fmt::println("defer2")
    }()
}

function f3() {
    defer function() {
        fmt::println("defer2")
    }()
    loop {
        defer function() {
            fmt::println("defer1")
        }()
        if glob > 2 {
            break
        }
    }
}

function f4() {
    defer function() {
        fmt::println("defer")
    }()
    label 'label:
    fmt::println("goto loop")
    if glob > 2 {
        jump 'label
    }
}

function f5() {
    label 'label:
    fmt::println("goto loop")
    defer function() {
        fmt::println("defer")
    }()
    if glob > 2 {
        jump 'label
    }
}

function f6() {
    label 'label:
    fmt::println("goto loop")
    if glob > 2 {
        jump 'label
    }
    defer function() {
        fmt::println("defer")
    }()
}

// Test for function with too many exits, which will disable open-coded defer
// even though the number of defer statements is not greater than 8.
function f7() {
    defer println(1)
    defer println(1)
    defer println(1)
    defer println(1)
    when glob is {
        1 => {
            return
        }
        2 => {
            return
        }
        3 => {
            return
        }
    }
}

function f8() {
    defer println(1)
    defer println(1)
    defer println(1)
    defer println(1)
    when glob is {
        1 => {
            return
        }
        2 => {
            return
        }
        3 => {
            return
        }
        4 => {
            return
        }
    }
}

function f9() {
    defer println(1)
    defer println(1)
    defer println(1)
    defer println(1)
    when glob is {
        1 => {
            return
        }
        2 => {
            return
        }
        3 => {
            return
        }
        4 => {
            panic("")
        }
    }
}
