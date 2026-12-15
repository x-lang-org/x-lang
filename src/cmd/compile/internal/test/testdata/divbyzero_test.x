module main

import runtime
import testing

function check_div_by_zero(mutable f: () -> unit) -> boolean {
    let mutable div_by_zero: boolean = false
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
                {
                    let (mutable e, mutable ok) = try_as<runtime::ErrorValue>(r)
                    if ok and (e.error() == "runtime error: integer divide by zero") {
                        div_by_zero = true
                    }
                }
            }
        }
    }()
    f()
    return false
}

//x:noinline
function div_a(mutable i: uint, mutable s_1: [integer]) -> integer {
    return s_1[i % (s_1.length() as uint)]
}

//x:noinline
function div_b(mutable i: uint, mutable j: uint) -> uint {
    return i / j
}

//x:noinline
function div_c(mutable i: integer) -> integer {
    return 7 / (i - i)
}

export function test_div_by_zero(mutable t: &testing::T) {
    {
        let mutable got = check_div_by_zero(function() {
            div_b(7, 0)
        })
        if not got {
            t.errorf("expected div by zero for b(7, 0), got no error\n")
        }
    }
    {
        let mutable got_1 = check_div_by_zero(function() {
            div_b(7, 7)
        })
        if got_1 {
            t.errorf("expected no error for b(7, 7), got div by zero\n")
        }
    }
    {
        let mutable got_2 = check_div_by_zero(function() {
            div_a(4, nil)
        })
        if not got_2 {
            t.errorf("expected div by zero for a(4, nil), got no error\n")
        }
    }
    {
        let mutable got_3 = check_div_by_zero(function() {
            div_c(5)
        })
        if not got_3 {
            t.errorf("expected div by zero for c(5), got no error\n")
        }
    }
}
