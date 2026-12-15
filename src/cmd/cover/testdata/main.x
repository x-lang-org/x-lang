// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test runner for coverage test. This file is not coverage-annotated; test.go is.
// It knows the coverage counter is called
// "thisNameMustBeVeryLongToCauseOverflowOfCounterIncrementStatementOntoNextLineForTest".

module main

import fmt
import os

function main() {
    test_all()
    verify()
}

struct Block {
    count: uint32,
    line: uint32,
}

let mutable counters = ({Block: boolean})::new()

// shorthand for the long counter variable.
let cover_test = &this_name_must_be_very_long_to_cause_overflow_of_counter_increment_statement_onto_next_line_for_test

// check records the location and expected value for a counter.
function check(mutable line: uint32, mutable count_1: uint32) {
    let mutable b = Block { count: count_1, line: line }
    counters[b] = true
}

// checkVal is a version of check that returns its extra argument,
// so it can be used in conditionals.
function check_val(mutable line: uint32, mutable count_1: uint32, mutable val: integer) -> integer {
    let mutable b = Block { count: count_1, line: line }
    counters[b] = true
    return val
}

export let mutable pass = true

// verify checks the expected counts against the actual. It runs after the test has completed.
function verify() {
    for b in counters.keys() {
        let (mutable got, mutable index) = count(b.line)
        if (b.count == ANYTHING) and (got != 0) {
            got = ANYTHING
        }
        if got != b.count {
            fmt::fprintf(os::stderr, "test_go:%d expected count %d got %d [counter %d]\n", b.line, b.count, got, index)
            pass = false
        }
    }
    verify_panic()
    if not pass {
        fmt::fprintf(os::stderr, "FAIL\n")
        os::exit(2)
    }
}

// verifyPanic is a special check for the known counter that should be
// after the panic call in testPanic.
function verify_panic() {
    if cover_test.count[PANIC_INDEX - 1] != 1 {
        fmt::fprintf(os::stderr, "bad before panic")
        pass = false
    }
    if cover_test.count[PANIC_INDEX] != 0 {
        fmt::fprintf(os::stderr, "bad at panic: %d should be 0\n", cover_test.count[PANIC_INDEX])
        pass = false
    }
    if cover_test.count[PANIC_INDEX + 1] != 1 {
        fmt::fprintf(os::stderr, "bad after panic")
        pass = false
    }
}

// count returns the count and index for the counter at the specified line.
function count(mutable line: uint32) -> (uint32, integer) {
    let mutable index = -1
    let mutable index_lo = (1e9 as uint32)
    let mutable perfect_index = -1
    for i in 0..<cover_test.count.length() {
        let (mutable lo, mutable hi) = (cover_test.pos[3 * i], cover_test.pos[(3 * i) + 1])
        if (lo == line) and (line == hi) {
            perfect_index = i
        }
        if ((lo <= line) and (line <= hi)) and (index_lo > lo) {
            index = i
            index_lo = lo
        }
    }
    if perfect_index >= 0 {
        return (cover_test.count[perfect_index], perfect_index)
    }
    if index == -1 {
        fmt::fprintln(os::stderr, "cover_test: no counter for line", line)
        pass = false
        return (0, 0)
    }
    return (cover_test.count[index], index)
}
