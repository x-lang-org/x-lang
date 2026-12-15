// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test control flow

module main

import testing

// nor_ssa calculates NOR(a, b).
// It is implemented in a way that generates
// phi control values.
function nor_ssa(mutable a_1: boolean, mutable b_1: boolean) -> boolean {
    let mutable c: boolean = false
    if a_1 {
        c = true
    }
    if b_1 {
        c = true
    }
    if c {
        return false
    }
    return true
}

function test_phi_control(mutable t: &testing::T) {
    let mutable tests_1 = ([[boolean; 3]; 4]) { ([boolean; 3]) { false, false, true }, ([boolean; 3]) { true, false, false }, ([boolean; 3]) { false, true, false }, ([boolean; 3]) { true, true, false } }
    for test_1 in tests_1 {
        let (mutable a_1, mutable b_1) = (test_1[0], test_1[1])
        let mutable got = nor_ssa(a_1, b_1)
        let mutable want = test_1[2]
        if want != got {
            t.errorf("nor(%t, %t)=%t got %t", a_1, b_1, want, got)
        }
    }
}

function empty_range_ssa(mutable b_1: [byte]) -> boolean {
    for x in b_1 {
        _ = x
    }
    return true
}

function test_empty_range(mutable t: &testing::T) {
    if not empty_range_ssa(([byte])::with_length(0)) {
        t.errorf("emptyRange_ssa([]byte{})=false, want true")
    }
}

function switch_ssa(mutable a_1: integer) -> integer {
    let mutable ret = 0
    when a_1 is {
        5 => {
            ret += 5
        }
        4 => {
            ret += 4
        }
        3 => {
            ret += 3
        }
        2 => {
            ret += 2
        }
        1 => {
            ret += 1
        }
    }
    return ret
}

function switch_nonconstcase(mutable n: integer, mutable c: integer) -> integer {
    when n is {
        1 => {
            return 1
        }
        2 => {
            return 2
        }
        c => {
            return 9
        }
        3 => {
            return 3
        }
        4 => {
            return 4
        }
    }
    return 0
}

function fallthrough_ssa(mutable a_1: integer) -> integer {
    let mutable ret = 0
    when a_1 is {
        5 => {
            ret += 1
            {
                ret += 1
                {
                    ret += 1
                    {
                        ret += 1
                        {
                            ret += 1
                        }
                    }
                }
            }
        }
        4 => {
            ret += 1
            {
                ret += 1
                {
                    ret += 1
                    {
                        ret += 1
                    }
                }
            }
        }
        3 => {
            ret += 1
            {
                ret += 1
                {
                    ret += 1
                }
            }
        }
        2 => {
            ret += 1
            {
                ret += 1
            }
        }
        1 => {
            ret += 1
        }
    }
    return ret
}

function test_fallthrough(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 6 {
            {
                let mutable got = fallthrough_ssa(i)
                if got != i {
                    t.errorf("fallthrough_ssa(i) = %d, wanted %d", got, i)
                }
            }
            i += 1
        }
    }
}

function test_switch(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 6 {
            {
                let mutable got = switch_ssa(i)
                if got != i {
                    t.errorf("switch_ssa(i) = %d, wanted %d", got, i)
                }
            }
            i += 1
        }
    }
    {
        let mutable got_1 = switch_nonconstcase(3, 3)
        if got_1 != 9 {
            t.errorf("switch_nonconstcase(3, 3) = %d, wanted 9", got_1)
        }
    }
}

struct Junk {
    step: integer,
}

// flagOverwrite_ssa is intended to reproduce an issue seen where a XOR
// was scheduled between a compare and branch, clearing flags.
//
//x:noinline
function flag_overwrite_ssa(mutable s_1: &Junk, mutable c: integer) -> integer {
    if ('0' <= c) and (c <= '9') {
        s_1.step = 0
        return 1
    }
    if (c == 'e') or (c == 'E') {
        s_1.step = 0
        return 2
    }
    s_1.step = 0
    return 3
}

function test_flag_overwrite(mutable t: &testing::T) {
    let mutable j = Junk {}
    {
        let mutable got = flag_overwrite_ssa(&j, ' ')
        if got != 3 {
            t.errorf("flagOverwrite_ssa = %d, wanted 3", got)
        }
    }
}

export function test_ctl(mutable t: &testing::T) {
    test_phi_control(t)
    test_empty_range(t)
    test_switch(t)
    test_fallthrough(t)
    test_flag_overwrite(t)
}
