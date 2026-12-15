// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This program is processed by the cover command, and then testAll is called.
// The test driver in main.go can then compare the coverage statistics with expectation.

// The word LINE is replaced by the line number in this file. When the file is executed,
// the coverage processing has changed the line numbers, so we can't use runtime.Caller.

module main

import unsafe as _

//x:linkname some_name some_name
let mutable some_name: integer

const ANYTHING = 1e9

function test_all() {
    test_simple()
    test_block_run()
    test_if()
    test_for()
    test_range()
    test_switch()
    test_type_switch()
    test_select1()
    test_select2()
    test_panic()
    test_empty_switches()
    test_function_literal()
    test_goto()
}

// The indexes of the counters in testPanic are known to main.go
const PANIC_INDEX = 3

// This test appears first because the index of its counters is known to main.go
function test_panic() {
    defer function() {
        recover()
    }()
    check(line, 1)
    panic("should not get next line")
    check(line, 0)
}

function test_simple() {
    check(line, 1)
}

function test_if() {
    if true {
        check(line, 1)
    } else {
        check(line, 0)
    }
    if false {
        check(line, 0)
    } else {
        check(line, 1)
    }
    {
        let mutable i = 0
        while i < 3 {
            if check_val(line, 3, i) <= 2 {
                check(line, 3)
            }
            if check_val(line, 3, i) <= 1 {
                check(line, 2)
            }
            if check_val(line, 3, i) <= 0 {
                check(line, 1)
            }
            i += 1
        }
    }
    {
        let mutable i_1 = 0
        while i_1 < 3 {
            if check_val(line, 3, i_1) <= 1 {
                check(line, 2)
            } else {
                check(line, 1)
            }
            i_1 += 1
        }
    }
    {
        let mutable i_2 = 0
        while i_2 < 3 {
            if check_val(line, 3, i_2) <= 0 {
                check(line, 1)
            } else if check_val(line, 2, i_2) <= 1 {
                check(line, 1)
            } else if check_val(line, 1, i_2) <= 2 {
                check(line, 1)
            } else if check_val(line, 0, i_2) <= 3 {
                check(line, 0)
            }
            i_2 += 1
        }
    }
    if function(mutable a: integer, mutable b: integer) -> boolean {
        return a < b
    }(3, 4) {
        check(line, 1)
    }
}

function test_for() {
    {
        let mutable i = 0
        while i < 10 {
            check(line, 10)
            function() {
                i += 1
                check(line, 10)
            }()
        }
    }
}

function test_range() {
    for f in ([() -> unit]) { function() {
        check(line, 1)
    } } {
        F()
        check(line, 1)
    }
}

function test_block_run() {
    check(line, 1)
    {
        check(line, 1)
    }
    {
        check(line, 1)
    }
    check(line, 1)
    {
        check(line, 1)
    }
    {
        check(line, 1)
    }
    check(line, 1)
}

function test_switch() {
    {
        let mutable i = 0
        while i < 5 {
            jump 'label2
            label 'label1:
            jump 'label1
            label 'label2:
            when i is {
                0 => {
                    check(line, 1)
                }
                1 => {
                    check(line, 1)
                }
                2 => {
                    check(line, 1)
                }
                _ => {
                    check(line, 2)
                }
            }
            function() {
                i += 1
                check(line, 5)
            }()
        }
    }
}

function test_type_switch() {
    let mutable x = ([any]) { 1, 2.0, "hi" }
    for v in x {
        {
            function() {
                check(line, 3)
            }()
            when v is {
                integer => {
                    check(line, 1)
                }
                float => {
                    check(line, 1)
                }
                string => {
                    check(line, 1)
                }
                complex64 => {
                    check(line, 0)
                }
                _ => {
                    check(line, 0)
                }
            }
        }
    }
}

function test_select1() {
    let mutable c_1 = Channel<integer>::new()
    concurrently { function() {
            {
                let mutable i = 0
                while i < 1000 {
                    c_1.send(i)
                    i += 1
                }
            }
        }() }
    loop {
        wait race {
            c_1.receive() => {
                check(line, ANYTHING)
            }
            c_1.receive() => {
                check(line, ANYTHING)
            }
            _ => {
                check(line, 1)
                return
            }
        }
    }
}

function test_select2() {
    let mutable c1 = Channel<integer>::new(1000)
    let mutable c2 = Channel<integer>::new(1000)
    {
        let mutable i = 0
        while i < 1000 {
            c1.send(i)
            c2.send(i)
            i += 1
        }
    }
    loop {
        wait race {
            c1.receive() => {
                check(line, 1000)
            }
            c2.receive() => {
                check(line, 1000)
            }
            _ => {
                check(line, 1)
                return
            }
        }
    }
}

// Empty control statements created syntax errors. This function
// is here just to be sure that those are handled correctly now.
function test_empty_switches() {
    check(line, 1)
    when 3 is {
    }
    check(line, 1)
    {
        let mutable i = assert_as<integer>((3 as (any)))
        when i is {
        }
    }
    check(line, 1)
    let mutable c_1 = Channel<integer>::new()
    concurrently { function() {
            check(line, 1)
            c_1.send(1)
            wait race {
            }
        }() }
    c_1.receive()
    check(line, 1)
}

function test_function_literal() {
    let mutable a = function(mutable f: () -> unit) -> Error {
        F()
        F()
        return nil
    }
    let mutable b = function(mutable f_1: () -> unit) -> boolean {
        F()
        F()
        return true
    }
    check(line, 1)
    a(function() {
        check(line, 2)
    })
    {
        let mutable err = a(function() {
            check(line, 2)
        })
        if err != nil {
        }
    }
    when b(function() {
        check(line, 2)
    }) is {
    }
    let mutable x = 2
    when x is {
        function() -> integer {
        check(line, 1)
        return 1
    }() => {
            check(line, 0)
            panic("2=1")
        }
        function() -> integer {
        check(line, 1)
        return 2
    }() => {
            check(line, 1)
        }
        function() -> integer {
        check(line, 0)
        return 3
    }() => {
            check(line, 0)
            panic("2=3")
        }
    }
}

function test_goto() {
    {
        let mutable i = 0
        while i < 2 {
            if i == 0 {
                jump 'label_
            }
            check(line, 1)
            label 'label_:
            check(line, 2)
            i += 1
        }
    }
    label 'loop_:
    loop {
        check(line, 1)
        break 'loop_
    }
}

// This comment didn't appear in generated go code.
function haha() {
    _ = 42
}

// Some someFunction.
//
//x:nosplit
function some_function() {
}
