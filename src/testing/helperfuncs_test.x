// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/helperfuncs_test.go
module testing_test

import sync
import testing

function not_helper(mutable t: &testing::T, msg: string) {
    t.common.error(msg)
}

function helper(mutable t: &testing::T, msg: string) {
    t.common.helper()
    t.common.error(msg)
}

function not_helper_calling_helper(t: &testing::T, msg: string) {
    helper(t, msg)
}

function helper_calling_helper(mutable t: &testing::T, msg: string) {
    t.common.helper()
    helper(t, msg)
}

function generic_helper<G>(mutable t: &testing::T, msg: string) {
    t.common.helper()
    t.common.error(msg)
}

let generic_int_helper = generic_helper<integer>

function test_test_helper(t: &testing::T) {
    test_helper(t)
}

function test_helper(mutable t: &testing::T) {
    not_helper(t, "0")
    helper(t, "1")
    not_helper_calling_helper(t, "2")
    helper_calling_helper(t, "3")
    let fn = function(msg: string) {
        t.common.helper()
        t.common.error(msg)
    }
    fn("4")
    t.run("sub", function(mutable t: &testing::T) {
        helper(t, "5")
        not_helper_calling_helper(t, "6")
        t.common.helper()
        t.common.error("7")
    })
    t.common.cleanup(function() {
        t.common.helper()
        t.common.error("10")
    })
    t.common.cleanup(function() {
        t.common.helper()
        t.common.error("9")
    })
    helper_sub_calling_helper(t, "11")
    recover_helper(t, "12")
    generic_helper<float>(t, "GenericFloat64")
    generic_int_helper(t, "GenericInt")
}

function parallel_test_helper(t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 5 {
            wg.add(1)
            concurrently { function() {
                not_helper_calling_helper(t, "parallel")
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
}

function helper_sub_calling_helper(mutable t: &testing::T, msg: string) {
    t.common.helper()
    t.run("sub2", function(mutable t: &testing::T) {
        t.common.helper()
        t.common.fatal(msg)
    })
}

function recover_helper(mutable t: &testing::T, msg: string) {
    t.common.helper()
    defer function() {
        t.common.helper()
        {
            let err = recover()
            if err != nil {
                t.common.errorf("recover %s", err)
            }
        }
    }()
    do_panic(t, msg)
}

function do_panic(mutable t: &testing::T, msg: string) {
    t.common.helper()
    panic(msg)
}

function range_helper(mutable t: &testing::T, msg: string) {
    t.common.helper()
    let iter = function(yield: (integer) -> boolean) {
        if yield(0) {
            yield(1)
        }
    }
    for _ in iter {
        t.common.error(msg)
    }
}

function range_helper_helper(t: &testing::T) {
    range_helper(t, "range")
}
