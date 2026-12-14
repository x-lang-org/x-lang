// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/rangefunc/rangefunc_test.go
module rangefunc_test

import fmt
import regexp
import slices
import testing

export type Seq<T> = ((T) -> boolean) -> unit

export type Seq2<T1, T2> = ((T1, T2) -> boolean) -> unit

// of_slice_index returns a Seq2 over the elements of s. It is equivalent
// to range s.
export function of_slice_index<T, S: [T]>(s: S) -> Seq2<integer, T> {
    return function(yield: (integer, T) -> boolean) {
        for (i, v) in s {
            if not yield(i, v) {
                return
            }
        }
        return
    }
}

// bad_of_slice_index is "bad" because it ignores the return value from yield
// and just keeps on iterating.
export function bad_of_slice_index<T, S: [T]>(s: S) -> Seq2<integer, T> {
    return function(yield: (integer, T) -> boolean) {
        for (i, v) in s {
            yield(i, v)
        }
        return
    }
}

// very_bad_of_slice_index is "very bad" because it ignores the return value from yield
// and just keeps on iterating, and also wraps that call in a defer-recover so it can
// keep on trying after the first panic.
export function very_bad_of_slice_index<T, S: [T]>(s: S) -> Seq2<integer, T> {
    return function(yield: (integer, T) -> boolean) {
        for (i, v) in s {
            function() {
                defer function() {
                    recover()
                }()
                yield(i, v)
            }()
        }
        return
    }
}

// swallow_panic_of_slice_index hides panics and converts them to normal return
export function swallow_panic_of_slice_index<T, S: [T]>(s: S) -> Seq2<integer, T> {
    return function(yield: (integer, T) -> boolean) {
        for (i, v) in s {
            let mutable done = false
            function() {
                defer function() {
                    {
                        let r = recover()
                        if r != nil {
                            done = true
                        }
                    }
                }()
                done = not yield(i, v)
            }()
            if done {
                return
            }
        }
        return
    }
}

// panicky_of_slice_index iterates the slice but panics if it exits the loop early
export function panicky_of_slice_index<T, S: [T]>(s: S) -> Seq2<integer, T> {
    return function(yield: (integer, T) -> boolean) {
        for (i, v) in s {
            if not yield(i, v) {
                panic(fmt::errorf("Panicky iterator panicking"))
            }
        }
        return
    }
}

// cooperative_bad_of_slice_index calls the loop body from a task after
// a ping on a channel, and returns recover()on that same channel.
export function cooperative_bad_of_slice_index<T, S: [T]>(s: S, proceed: Channel<any>) -> Seq2<integer, T> {
    return function(yield: (integer, T) -> boolean) {
        for (i, v) in s {
            if not yield(i, v) {
                concurrently { function() {
                    proceed.receive()
                    defer function() {
                        proceed.send(recover())
                    }()
                    yield(0, s[0])
                }() }
                return
            }
        }
        return
    }
}

// TrickyIterator is a type intended to test whether an iterator that
// calls a yield function after loop exit must inevitably escape the
// closure; this might be relevant to future checking/optimization.
export struct TrickyIterator {
    yield: (integer, integer) -> boolean,
}

function (mutable ti: &TrickyIterator).iter_echo(s: [integer]) -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        for (i, v) in s {
            if not yield(i, v) {
                ti.yield = yield
                return
            }
            if ti.yield != nil and not ti.yield(i, v) {
                return
            }
        }
        ti.yield = yield
        return
    }
}

function (mutable ti: &TrickyIterator).iter_all(s: [integer]) -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        ti.yield = yield
        for (i, v) in s {
            if not yield(i, v) {
                return
            }
        }
        return
    }
}

function (mutable ti: &TrickyIterator).iter_one(s: [integer]) -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        ti.yield = yield
        if s.length() > 0 {
            yield(0, s[0])
        }
        return
    }
}

function (mutable ti: &TrickyIterator).iter_zero(s: [integer]) -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        ti.yield = yield
        return
    }
}

function (ti: &TrickyIterator).fail() {
    if ti.yield != nil {
        ti.yield(1, 1)
    }
}

export const DONE = 0

export const READY = 1

export const PANIC = 2

export const EXHAUSTED = 3

export const MISSING_PANIC = 4

// check2 wraps the function body passed to iterator forall
// in code that ensures that it cannot (successfully) be called
// either after body return false (control flow out of loop) or
// forall itself returns (the iteration is now done).
// Note that this can catch errors before the inserted checks.
export function check2<U, V>(forall: Seq2<U, V>) -> Seq2<U, V> {
    return function(body: (U, V) -> boolean) {
        let mutable state = READY
        forall(function(u: U, v: V) -> boolean {
            let tmp = state
            state = PANIC
            if tmp != READY {
                panic(fail[tmp])
            }
            let ret = body(u, v)
            if ret {
                state = READY
            } else {
                state = DONE
            }
            return ret
        })
        if state == PANIC {
            panic(fail[MISSING_PANIC])
        }
        state = EXHAUSTED
    }
}

export function check<U>(forall: Seq<U>) -> Seq<U> {
    return function(body: (U) -> boolean) {
        let mutable state = READY
        forall(function(u: U) -> boolean {
            let tmp = state
            state = PANIC
            if tmp != READY {
                panic(fail[tmp])
            }
            let ret = body(u)
            if ret {
                state = READY
            } else {
                state = DONE
            }
            return ret
        })
        if state == PANIC {
            panic(fail[MISSING_PANIC])
        }
        state = EXHAUSTED
    }
}

function match_error(r: any, x: string) -> boolean {
    if r == nil {
        return false
    }
    if x == "" {
        return true
    }
    {
        let (p, ok) = try_as<ErrorString>(r)
        if ok {
            return p.error() == x
        }
    }
    {
        let (p, ok) = try_as<Error>(r)
        if ok {
            let (mutable e, err) = regexp::compile(x)
            if err != nil {
                panic(fmt::errorf("Bad regexp '%s' passed to matchError", x))
            }
            return e.match_string(p.error())
        }
    }
    return false
}

function match_error_helper(mutable t: &testing::T, r: any, x: string) {
    if match_error(r, x) {
        t.common.logf("Saw expected panic '%v'", r)
    } else {
        t.common.errorf("Saw wrong panic '%v', expected '%s'", r, x)
    }
}

// An errorString represents a runtime error described by a single string.
type ErrorString = string

export function (e: ErrorString).error() -> string {
    return e as string
}

// RERR_ is for runtime error, and may be regexps/substrings, to simplify use of tests with tools
export const RERR_DONE = "runtime error: range function continued iteration after function for loop body returned false"

export const RERR_PANIC = "runtime error: range function continued iteration after loop body panic"

export const RERR_EXHAUSTED = "runtime error: range function continued iteration after whole loop exit"

export const RERR_MISSING = "runtime error: range function recovered a loop body panic and did not resume panicking"

// CERR_ is for checked errors in the Check combinator defined above, and should be literal strings
export const CERR_PFX = "checked rangefunc error: "

export const CERR_DONE = CERR_PFX + "loop iteration after body done"

export const CERR_PANIC = CERR_PFX + "loop iteration after panic"

export const CERR_EXHAUSTED = CERR_PFX + "loop iteration after iterator exit"

export const CERR_MISSING = CERR_PFX + "loop iterator swallowed panic"

let fail: [Error] = [
    CERR_DONE as ErrorString, (CERR_PFX + "loop iterator, unexpected error") as ErrorString,
    CERR_PANIC as ErrorString, CERR_EXHAUSTED as ErrorString, CERR_MISSING as ErrorString
]

// test_no_vars ensures that versions of rangefunc that use zero or one
// iteration variable (instead of two) run the proper number of times
// and in the one variable case supply the proper values.
// For #65236.
export function test_no_vars(mutable t: &testing::T) {
    let mutable i = 0
    let mutable k = 0
    for _ in check2(of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])) {
        i += 1
    }
    for j in check2(of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])) {
        k += j
    }
    if i != 10 {
        t.common.errorf("Expected 10, got %d", i)
    }
    if k != 45 {
        t.common.errorf("Expected 45, got %d", k)
    }
}

export function test_check(mutable t: &testing::T) {
    let mutable i = 0
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, CERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    for (_, x) in check2(bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])) {
        i += x
        if i > 4 * 9 {
            break
        }
    }
}

export function test_cooperative_bad_of_slice_index(mutable t: &testing::T) {
    let mutable i = 0
    let proceed = Channel<any>::new()
    for (_, x) in cooperative_bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], proceed) {
        i += x
        if i >= 36 {
            break
        }
    }
    proceed.send(true)
    {
        let r = proceed.receive()
        if r != nil {
            if match_error(r, RERR_EXHAUSTED) {
                t.common.logf("Saw expected panic '%v'", r)
            } else {
                t.common.errorf("Saw wrong panic '%v'", r)
            }
        } else {
            t.common.error("Wanted to see a failure")
        }
    }
    if i != 36 {
        t.common.errorf("Expected i == 36, saw %d instead", i)
    } else {
        t.common.logf("i = %d", i)
    }
}

export function test_cooperative_bad_of_slice_index_check(mutable t: &testing::T) {
    let mutable i = 0
    let proceed = Channel<any>::new()
    for (_, x) in check2(cooperative_bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], proceed)) {
        i += x
        if i >= 36 {
            break
        }
    }
    proceed.send(true)
    {
        let r = proceed.receive()
        if r != nil {
            if match_error(r, CERR_EXHAUSTED) {
                t.common.logf("Saw expected panic '%v'", r)
            } else {
                t.common.errorf("Saw wrong panic '%v'", r)
            }
        } else {
            t.common.error("Wanted to see a failure")
        }
    }
    if i != 36 {
        t.common.errorf("Expected i == 36, saw %d instead", i)
    } else {
        t.common.logf("i = %d", i)
    }
}

export function test_tricky_iter_all(mutable t: &testing::T) {
    let mutable trick_it_all = TrickyIterator {}
    let mutable i = 0
    for (_, x) in trick_it_all.iter_all([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
        i += x
        if i >= 36 {
            break
        }
    }
    if i != 36 {
        t.common.errorf("Expected i == 36, saw %d instead", i)
    } else {
        t.common.logf("i = %d", i)
    }
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_EXHAUSTED) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    trick_it_all.fail()
}

export function test_tricky_iter_one(mutable t: &testing::T) {
    let mutable trick_it_one = TrickyIterator {}
    let mutable i = 0
    for (_, x) in trick_it_one.iter_one([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
        i += x
        if i >= 36 {
            break
        }
    }
    t.common.logf("i = %d", i)
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_EXHAUSTED) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    trick_it_one.fail()
}

export function test_tricky_iter_zero(mutable t: &testing::T) {
    let mutable trick_it_zero = TrickyIterator {}
    let mutable i = 0
    for (_, x) in trick_it_zero.iter_zero([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
        i += x
        if i >= 36 {
            break
        }
    }
    t.common.logf("i = %d", i)
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_EXHAUSTED) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    trick_it_zero.fail()
}

export function test_tricky_iter_zero_check(mutable t: &testing::T) {
    let mutable trick_it_zero = TrickyIterator {}
    let mutable i = 0
    for (_, x) in check2(trick_it_zero.iter_zero([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])) {
        i += x
        if i >= 36 {
            break
        }
    }
    t.common.logf("i = %d", i)
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, CERR_EXHAUSTED) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    trick_it_zero.fail()
}

export function test_tricky_iter_echo(mutable t: &testing::T) {
    let mutable trick_it_all = TrickyIterator {}
    let mutable i = 0
    for (_, x) in trick_it_all.iter_all([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
        t.common.logf("first loop i=%d", i)
        i += x
        if i >= 10 {
            break
        }
    }
    if i != 10 {
        t.common.errorf("Expected i == 10, saw %d instead", i)
    } else {
        t.common.logf("i = %d", i)
    }
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_EXHAUSTED) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    i = 0
    for (_, x) in trick_it_all.iter_echo([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
        t.common.logf("second loop i=%d", i)
        if x >= 5 {
            break
        }
    }
}

export function test_tricky_iter_echo2(mutable t: &testing::T) {
    let mutable trick_it_all = TrickyIterator {}
    let mutable i: integer = 0
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_EXHAUSTED) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    for k in 0..<2 {
        i = 0
        for (_, x) in trick_it_all.iter_echo([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            t.common.logf("k,x,i=%d,%d,%d", k, x, i)
            i += x
            if i >= 10 {
                break
            }
        }
        t.common.logf("i = %d", i)
        if i != 10 {
            t.common.errorf("Expected i == 10, saw %d instead", i)
        }
    }
}

// test_break1 should just work, with well-behaved iterators.
// (The misbehaving iterator detector should not trigger.)
export function test_break1(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, -1, 1, 2, -2, 1, 2, -3]
    for (_, x) in of_slice_index([-1, -2, -3, -4]) {
        if x == -4 {
            break
        }
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                break
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_break2 should just work, with well-behaved iterators.
// (The misbehaving iterator detector should not trigger.)
export function test_break2(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, -1, 1, 2, -2, 1, 2, -3]
    label 'outer:
    for (_, x) in of_slice_index([-1, -2, -3, -4]) {
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                break
            }
            if x == -4 {
                break 'outer
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_continue should just work, with well-behaved iterators.
// (The misbehaving iterator detector should not trigger.)
export function test_continue(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [-1, 1, 2, -2, 1, 2, -3, 1, 2, -4]
    label 'outer:
    for (_, x) in of_slice_index([-1, -2, -3, -4]) {
        result = result.appending(x)
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                continue 'outer
            }
            if x == -4 {
                break 'outer
            }
            result = result.appending(y)
        }
        result = result.appending(x - 10)
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_break3 should just work, with well-behaved iterators.
// (The misbehaving iterator detector should not trigger.)
export function test_break3(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [100, 10, 2, 4, 200, 10, 2, 4, 20, 2, 4, 300, 10, 2, 4, 20, 2, 4, 30]
    label 'x:
    for (_, x) in of_slice_index([100, 200, 300, 400]) {
        label 'y:
        for (_, y) in of_slice_index([10, 20, 30, 40]) {
            if 10 * y >= x {
                break
            }
            result = result.appending(y)
            if y == 30 {
                continue 'x
            }
            label 'z:
            for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                if z & 1 == 1 {
                    continue 'z
                }
                result = result.appending(z)
                if z >= 4 {
                    continue 'y
                }
            }
            result = result.appending(-y)
        }
        result = result.appending(x)
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_break1_bad_a should end in a panic when the outer-loop's
// single-level break is ignore by BadOfSliceIndex
export function test_break1_bad_a(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, -1, 1, 2, -2, 1, 2, -3]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    for (_, x) in bad_of_slice_index([-1, -2, -3, -4, -5]) {
        if x == -4 {
            break
        }
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                break
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
}

// test_break1_bad_b should end in a panic, sooner, when the inner-loop's
// (nested) single-level break is ignored by BadOfSliceIndex
export function test_break1_bad_b(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        if x == -4 {
            break
        }
        for (_, y) in bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                break
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
}

// test_multi_cont0 tests multilevel continue with no bad iterators
// (it should just work)
export function test_multi_cont0(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4, 2000]
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in of_slice_index([100, 200, 300, 400]) {
            for (_, y) in of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        continue 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_cont1 tests multilevel continue with a bad iterator
// in the outermost loop exited by the continue.
export function test_multi_cont1(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in bad_of_slice_index([100, 200, 300, 400]) {
            for (_, y) in of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        continue 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_cont2 tests multilevel continue with a bad iterator
// in a middle loop exited by the continue.
export function test_multi_cont2(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in of_slice_index([100, 200, 300, 400]) {
            for (_, y) in bad_of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        continue 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_cont3 tests multilevel continue with a bad iterator
// in the innermost loop exited by the continue.
export function test_multi_cont3(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in of_slice_index([100, 200, 300, 400]) {
            for (_, y) in of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        continue 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_break0 tests multilevel break with a bad iterator
// in the outermost loop exited by the break (the outermost loop).
export function test_multi_break0(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in bad_of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in of_slice_index([100, 200, 300, 400]) {
            for (_, y) in of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        break 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_break1 tests multilevel break with a bad iterator
// in an intermediate loop exited by the break.
export function test_multi_break1(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in bad_of_slice_index([100, 200, 300, 400]) {
            for (_, y) in of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        break 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_break2 tests multilevel break with two bad iterators
// in intermediate loops exited by the break.
export function test_multi_break2(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in bad_of_slice_index([100, 200, 300, 400]) {
            for (_, y) in bad_of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        break 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_multi_break3 tests multilevel break with the bad iterator
// in the innermost loop exited by the break.
export function test_multi_break3(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1000, 10, 2, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    label 'w:
    for (_, w) in of_slice_index([1000, 2000]) {
        result = result.appending(w)
        if w == 2000 {
            break
        }
        for (_, x) in of_slice_index([100, 200, 300, 400]) {
            for (_, y) in of_slice_index([10, 20, 30, 40]) {
                result = result.appending(y)
                for (_, z) in bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
                    if z & 1 == 1 {
                        continue
                    }
                    result = result.appending(z)
                    if z >= 4 {
                        break 'w
                    }
                }
                result = result.appending(-y)
            }
            result = result.appending(x)
        }
    }
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

export function test_panicky_iterator1(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, 3, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, "Panicky iterator panicking") {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    for (_, z) in panicky_of_slice_index([1, 2, 3, 4]) {
        result = result.appending(z)
        if z == 4 {
            break
        }
    }
}

export function test_panicky_iterator1_check(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, 3, 4]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, "Panicky iterator panicking") {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    for (_, z) in check2(panicky_of_slice_index([1, 2, 3, 4])) {
        result = result.appending(z)
        if z == 4 {
            break
        }
    }
}

export function test_panicky_iterator2(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [100, 10, 1, 2]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_MISSING) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result was %v", result)
            }
        }
    }()
    for (_, x) in of_slice_index([100, 200]) {
        result = result.appending(x)
        label 'y:
        for (_, y) in very_bad_of_slice_index([10, 20]) {
            result = result.appending(y)
            for (k, z) in panicky_of_slice_index([1, 2]) {
                result = result.appending(z)
                if k == 1 {
                    break 'y
                }
            }
        }
    }
}

export function test_panicky_iterator2_check(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [100, 10, 1, 2]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, CERR_MISSING) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a panic, result was %v", result)
            }
        }
    }()
    for (_, x) in check2(of_slice_index([100, 200])) {
        result = result.appending(x)
        label 'y:
        for (_, y) in check2(very_bad_of_slice_index([10, 20])) {
            result = result.appending(y)
            for (k, z) in check2(panicky_of_slice_index([1, 2])) {
                result = result.appending(z)
                if k == 1 {
                    break 'y
                }
            }
        }
    }
}

export function test_panicky_iterator3(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [100, 10, 1, 2]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_MISSING) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a panic, result was %v", result)
            }
        }
    }()
    for (_, x) in of_slice_index([100, 200]) {
        result = result.appending(x)
        label 'y:
        for (_, y) in very_bad_of_slice_index([10, 20]) {
            result = result.appending(y)
            for (k, z) in of_slice_index([1, 2]) {
                result = result.appending(z)
                if k == 1 {
                    break 'y
                }
            }
        }
    }
}

export function test_panicky_iterator3_check(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [100, 10, 1, 2]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, CERR_MISSING) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a panic, result was %v", result)
            }
        }
    }()
    for (_, x) in check2(of_slice_index([100, 200])) {
        result = result.appending(x)
        label 'y:
        for (_, y) in check2(very_bad_of_slice_index([10, 20])) {
            result = result.appending(y)
            for (k, z) in check2(of_slice_index([1, 2])) {
                result = result.appending(z)
                if k == 1 {
                    break 'y
                }
            }
        }
    }
}

export function test_panicky_iterator4(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, 3]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_MISSING) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a panic, result was %v", result)
            }
        }
    }()
    for (_, x) in swallow_panic_of_slice_index([1, 2, 3, 4]) {
        result = result.appending(x)
        if x == 3 {
            panic("x is 3")
        }
    }
}

export function test_panicky_iterator4_check(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, 3]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, CERR_MISSING) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("Expected %v, got %v", expect, result)
                }
            } else {
                t.common.errorf("Wanted to see a panic, result was %v", result)
            }
        }
    }()
    for (_, x) in check2(swallow_panic_of_slice_index([1, 2, 3, 4])) {
        result = result.appending(x)
        if x == 3 {
            panic("x is 3")
        }
    }
}

// very_bad tests that a loop nest behaves sensibly in the face of a
// "very bad" iterator.  In this case, "sensibly" means that the
// break out of X still occurs after the very bad iterator finally
// quits running (the control flow bread crumbs remain.)
function very_bad(s: [integer]) -> [integer] {
    let mutable result: [integer] = nil
    label 'x:
    for (_, x) in of_slice_index([1, 2, 3]) {
        result = result.appending(x)
        for (_, y) in very_bad_of_slice_index(s) {
            result = result.appending(y)
            break 'x
        }
        for (_, z) in of_slice_index([100, 200, 300]) {
            result = result.appending(z)
            if z == 100 {
                break
            }
        }
    }
    return result
}

// very_bad_check wraps a "very bad" iterator with Check,
// demonstrating that the very bad iterator also hides panics
// thrown by Check.
function very_bad_check(s: [integer]) -> [integer] {
    let mutable result: [integer] = nil
    label 'x:
    for (_, x) in of_slice_index([1, 2, 3]) {
        result = result.appending(x)
        for (_, y) in check2(very_bad_of_slice_index(s)) {
            result = result.appending(y)
            break 'x
        }
        for (_, z) in of_slice_index([100, 200, 300]) {
            result = result.appending(z)
            if z == 100 {
                break
            }
        }
    }
    return result
}

// okay is the not-bad version of veryBad.
// They should behave the same.
function okay(s: [integer]) -> [integer] {
    let mutable result: [integer] = nil
    label 'x:
    for (_, x) in of_slice_index([1, 2, 3]) {
        result = result.appending(x)
        for (_, y) in of_slice_index(s) {
            result = result.appending(y)
            break 'x
        }
        for (_, z) in of_slice_index([100, 200, 300]) {
            result = result.appending(z)
            if z == 100 {
                break
            }
        }
    }
    return result
}

// test_very_bad1 checks the behavior of an extremely poorly behaved iterator.
export function test_very_bad1(mutable t: &testing::T) {
    let expect = []
    let mutable result: [integer] = nil
    defer function() {
        {
            let r = recover()
            if r != nil {
                expect_panic(t, r, RERR_MISSING)
                if not slices::equal(expect, result) {
                    t.common.errorf("(Inner) Expected %v, got %v", expect, result)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    result = very_bad([10, 20, 30, 40, 50])
}

function expect_panic(mutable t: &testing::T, r: any, s: string) {
    if match_error(r, s) {
        t.common.logf("Saw expected panic '%v'", r)
    } else {
        t.common.errorf("Saw wrong panic '%v'", r)
    }
}

function expect_error(mutable t: &testing::T, err: any, s: string) {
    if match_error(err, s) {
        t.common.logf("Saw expected error '%v'", err)
    } else {
        t.common.errorf("Saw wrong error '%v'", err)
    }
}

// test_very_bad2 checks the behavior of an extremely poorly behaved iterator.
export function test_very_bad2(mutable t: &testing::T) {
    let mutable result = []
    let expect = []
    defer function() {
        {
            let r = recover()
            if r != nil {
                expect_panic(t, r, RERR_MISSING)
                if not slices::equal(expect, result) {
                    t.common.errorf("(Inner) Expected %v, got %v", expect, result)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    result = very_bad([10, 20, 30, 40])
}

// test_very_bad_check checks the behavior of an extremely poorly behaved iterator,
// which also suppresses the exceptions from "Check"
export function test_very_bad_check(mutable t: &testing::T) {
    let expect = []
    let mutable result: [integer] = nil
    defer function() {
        {
            let r = recover()
            if r != nil {
                expect_panic(t, r, CERR_MISSING)
            }
        }
        if not slices::equal(expect, result) {
            t.common.errorf("Expected %v, got %v", expect, result)
        }
    }()
    result = very_bad_check([10, 20, 30, 40])
}

// test_ok is the nice version of the very bad iterator.
export function test_ok(mutable t: &testing::T) {
    let result = okay([10, 20, 30, 40, 50])
    let expect = [1, 10]
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
}

// test_break1_bad_defer_inner checks that defer behaves properly even in
// the presence of loop bodies panicking out of bad iterators.
// (i.e., the instrumentation did not break defer in these loops)
function test_break1_bad_defer_inner(mutable t: &testing::T) -> [integer] {
    let mutable result: [integer] = nil
    let expect = [1, 2, -1, 1, 2, -2, 1, 2, -3, -30, -20, -10]
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_DONE) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
                if not slices::equal(expect, result) {
                    t.common.errorf("(Inner) Expected %v, got %v", expect, result)
                }
            } else {
                t.common.error("Wanted to see a failure")
            }
        }
    }()
    for (_, x) in bad_of_slice_index([-1, -2, -3, -4, -5]) {
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                break
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    return result
}

export function test_break1_bad_defer(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [1, 2, -1, 1, 2, -2, 1, 2, -3, -30, -20, -10]
    result = test_break1_bad_defer_inner(t)
    if not slices::equal(expect, result) {
        t.common.errorf("(Outer) Expected %v, got %v", expect, result)
    }
}

// test_return1 has no bad iterators.
function test_return1(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                return (result, err)
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    return (result, err)
}

// test_return2 has an outermost bad iterator
function test_return2(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in bad_of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                return (result, err)
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    return (result, err)
}

// test_return3 has an innermost bad iterator
function test_return3(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                return (result, err)
            }
            result = result.appending(y)
        }
    }
    return (result, err)
}

// test_return4 has no bad iterators, but exercises  return variable rewriting
// differs from testReturn1 because deferred append to "result" does not change
// the return value in this case.
function test_return4(t: &testing::T) -> ([integer], [integer], any) {
    let mutable err: any = nil
    let mutable result: [integer] = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                return (result, result, nil)
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    return (nil, nil, err)
}

// test_returns checks that returns through bad iterators behave properly,
// for inner and outer bad iterators.
export function test_returns(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let mutable result2: [integer] = nil
    let expect = [-1, 1, 2, -10]
    let expect2 = [-1, 1, 2]
    let mutable err: any = nil
    (result, err) = test_return1(t)
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
    if err != nil {
        t.common.errorf("Unexpected error %v", err)
    }
    (result, err) = test_return2(t)
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
    if err == nil {
        t.common.errorf("Missing expected error")
    } else {
        if match_error(err, RERR_DONE) {
            t.common.logf("Saw expected panic '%v'", err)
        } else {
            t.common.errorf("Saw wrong panic '%v'", err)
        }
    }
    (result, err) = test_return3(t)
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
    if err == nil {
        t.common.errorf("Missing expected error")
    } else {
        if match_error(err, RERR_DONE) {
            t.common.logf("Saw expected panic '%v'", err)
        } else {
            t.common.errorf("Saw wrong panic '%v'", err)
        }
    }
    (result, result2, err) = test_return4(t)
    if not slices::equal(expect2, result) {
        t.common.errorf("Expected %v, got %v", expect2, result)
    }
    if not slices::equal(expect2, result2) {
        t.common.errorf("Expected %v, got %v", expect2, result2)
    }
    if err != nil {
        t.common.errorf("Unexpected error %v", err)
    }
}

// test_goto_a1 tests loop-nest-internal goto, no bad iterators.
function test_goto_a1(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                jump 'a
            }
            result = result.appending(y)
        }
        result = result.appending(x)
        label 'a:
    }
    return (result, err)
}

// test_goto_a2 tests loop-nest-internal goto, outer bad iterator.
function test_goto_a2(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in bad_of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                jump 'a
            }
            result = result.appending(y)
        }
        result = result.appending(x)
        label 'a:
    }
    return (result, err)
}

// test_goto_a3 tests loop-nest-internal goto, inner bad iterator.
function test_goto_a3(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                jump 'a
            }
            result = result.appending(y)
        }
        result = result.appending(x)
        label 'a:
    }
    return (result, err)
}

export function test_goto_a(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [-1, 1, 2, -2, 1, 2, -3, 1, 2, -4, -30, -20, -10]
    let expect3 = [-1, 1, 2, -10]
    let mutable err: any = nil
    (result, err) = test_goto_a1(t)
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
    if err != nil {
        t.common.errorf("Unexpected error %v", err)
    }
    (result, err) = test_goto_a2(t)
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
    if err == nil {
        t.common.errorf("Missing expected error")
    } else {
        if match_error(err, RERR_DONE) {
            t.common.logf("Saw expected panic '%v'", err)
        } else {
            t.common.errorf("Saw wrong panic '%v'", err)
        }
    }
    (result, err) = test_goto_a3(t)
    if not slices::equal(expect3, result) {
        t.common.errorf("Expected %v, got %v", expect3, result)
    }
    if err == nil {
        t.common.errorf("Missing expected error")
    } else {
        if match_error(err, RERR_DONE) {
            t.common.logf("Saw expected panic '%v'", err)
        } else {
            t.common.errorf("Saw wrong panic '%v'", err)
        }
    }
}

// test_goto_b1 tests loop-nest-exiting goto, no bad iterators.
function test_goto_b1(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                jump 'b
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    label 'b:
    result = result.appending(999)
    return (result, err)
}

// test_goto_b2 tests loop-nest-exiting goto, outer bad iterator.
function test_goto_b2(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in bad_of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                jump 'b
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    label 'b:
    result = result.appending(999)
    return (result, err)
}

// test_goto_b3 tests loop-nest-exiting goto, inner bad iterator.
function test_goto_b3(t: &testing::T) -> ([integer], any) {
    let mutable result: [integer] = nil
    let mutable err: any = nil
    defer function() {
        err = recover()
    }()
    for (_, x) in of_slice_index([-1, -2, -3, -4, -5]) {
        result = result.appending(x)
        if x == -4 {
            break
        }
        defer function() {
            result = result.appending(x * 10)
        }()
        for (_, y) in bad_of_slice_index([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
            if y == 3 {
                jump 'b
            }
            result = result.appending(y)
        }
        result = result.appending(x)
    }
    label 'b:
    result = result.appending(999)
    return (result, err)
}

export function test_goto_b(mutable t: &testing::T) {
    let mutable result: [integer] = nil
    let expect = [-1, 1, 2, 999, -10]
    let expect_x = [-1, 1, 2, -10]
    let mutable err: any = nil
    (result, err) = test_goto_b1(t)
    if not slices::equal(expect, result) {
        t.common.errorf("Expected %v, got %v", expect, result)
    }
    if err != nil {
        t.common.errorf("Unexpected error %v", err)
    }
    (result, err) = test_goto_b2(t)
    if not slices::equal(expect_x, result) {
        t.common.errorf("Expected %v, got %v", expect_x, result)
    }
    if err == nil {
        t.common.errorf("Missing expected error")
    } else {
        if match_error(err, RERR_DONE) {
            t.common.logf("Saw expected panic '%v'", err)
        } else {
            t.common.errorf("Saw wrong panic '%v'", err)
        }
    }
    (result, err) = test_goto_b3(t)
    if not slices::equal(expect_x, result) {
        t.common.errorf("Expected %v, got %v", expect_x, result)
    }
    if err == nil {
        t.common.errorf("Missing expected error")
    } else {
        match_error_helper(t, err, RERR_DONE)
    }
}

// once returns an iterator that runs its loop body once with the supplied value
function once<T>(x: T) -> Seq<T> {
    return function(yield: (T) -> boolean) {
        yield(x)
    }
}

// terrify converts an iterator into one that panics with the supplied string
// if/when the loop body terminates early (returns false, for break, goto, outer
// continue, or return).
function terrify<T>(s: string, forall: Seq<T>) -> Seq<T> {
    return function(yield: (T) -> boolean) {
        forall(function(v: T) -> boolean {
            if not yield(v) {
                panic(s)
            }
            return true
        })
    }
}

function use<T>(_: T) {
}

// f runs a not-rangefunc iterator that recovers from a panic that follows execution of a return.
// what does f return?
function f() -> string {
    defer function() {
        recover()
    }()
    defer panic("f panic")
    for s in ["f return"] {
        return s
    }
    return "f not reached"
}

// g runs a rangefunc iterator that recovers from a panic that follows execution of a return.
// what does g return?
function g() -> string {
    defer function() {
        recover()
    }()
    for s in terrify("g panic", once("g return")) {
        return s
    }
    return "g not reached"
}

// h runs a rangefunc iterator that recovers from a panic that follows execution of a return.
// the panic occurs in the rangefunc iterator itself.
// what does h return?
function h() -> string {
    defer function() {
        recover()
    }()
    for s in terrify("h panic", once("h return")) {
        let hash_s = s
        use(hash_s)
        return s
    }
    return "h not reached"
}

function j() -> string {
    let mutable hash_s: string = ""
    defer function() {
        recover()
    }()
    for s in terrify("j panic", once("j return")) {
        hash_s = s
        return hash_s
    }
    return "j not reached"
}

// k runs a rangefunc iterator that recovers from a panic that follows execution of a return.
// the panic occurs in the rangefunc iterator itself.
// k includes an additional mechanism to for making the return happen
// what does k return?
function k() -> string {
    let mutable hash_s: string = ""
    let ret_val = function(s: string) {
        hash_s = s
    }
    defer function() {
        recover()
    }()
    for s in terrify("k panic", once("k return")) {
        ret_val(s)
        return hash_s
    }
    return "k not reached"
}

function m() -> string {
    let mutable hash_s: string = ""
    let ret_val = function(s: string) {
        hash_s = s
    }
    defer function() {
        recover()
    }()
    for s in terrify("m panic", once("m return")) {
        defer ret_val(s)
        return s + ", but should be replaced in a defer"
    }
    return "m not reached"
}

function n() -> string {
    defer function() {
        recover()
    }()
    for s in terrify("n panic", once("n return")) {
        return s + function(s: string) -> string {
            defer function() {
                recover()
            }()
            for s in terrify("n closure panic", once(s)) {
                return s
            }
            return "n closure not reached"
        }(" and n closure return")
    }
    return "n not reached"
}

struct TerrifyTestCase {
    f: () -> string,
    e: string,
}

export function test_panic_returns(mutable t: &testing::T) {
    let tcs: [TerrifyTestCase] = [
        TerrifyTestCase { f: f, e: "f return" }, TerrifyTestCase { f: g, e: "g return" },
        TerrifyTestCase { f: h, e: "h return" }, TerrifyTestCase { f: k, e: "k return" },
        TerrifyTestCase { f: j, e: "j return" }, TerrifyTestCase { f: m, e: "m return" },
        TerrifyTestCase { f: n, e: "n return and n closure return" }
    ]
    for tc in tcs {
        let got = tc.f()
        if got != tc.e {
            t.common.errorf("Got %s expected %s", got, tc.e)
        } else {
            t.common.logf("Got expected %s", got)
        }
    }
}

// twice calls yield twice, the first time defer-recover-saving any panic,
// for re-panicking later if the second call to yield does not also panic.
// If the first call panicked, the second call ought to also panic because
// it was called after a panic-termination of the loop body.
function twice<T>(x: T, y: T) -> Seq<T> {
    return function(yield: (T) -> boolean) {
        let mutable p: any = nil
        let mutable done = false
        function() {
            defer function() {
                p = recover()
            }()
            done = not yield(x)
        }()
        if done {
            return
        }
        yield(y)
        if p != nil {
            panic(p)
        }
    }
}

export function test_run_body_after_panic(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, RERR_PANIC) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result")
            }
        }
    }()
    for x in twice(0, 1) {
        if x == 0 {
            panic("x is zero")
        }
    }
}

export function test_run_body_after_panic_check(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                if match_error(r, CERR_PANIC) {
                    t.common.logf("Saw expected panic '%v'", r)
                } else {
                    t.common.errorf("Saw wrong panic '%v'", r)
                }
            } else {
                t.common.errorf("Wanted to see a failure, result")
            }
        }
    }()
    for x in check(twice(0, 1)) {
        if x == 0 {
            panic("x is zero")
        }
    }
}

export function test_two_level_return(mutable t: &testing::T) {
    let f = function() -> integer {
        for a in twice(0, 1) {
            for b in twice(0, 2) {
                let x = a + b
                t.common.logf("x=%d", x)
                if x == 3 {
                    return x
                }
            }
        }
        return -1
    }
    let y = f()
    if y != 3 {
        t.common.errorf("Expected y=3, got y=%d\n", y)
    }
}

export function test_two_level_return_check(mutable t: &testing::T) {
    let f = function() -> integer {
        for a in check(twice(0, 1)) {
            for b in check(twice(0, 2)) {
                let x = a + b
                t.common.logf("a=%d, b=%d, x=%d", a, b, x)
                if x == 3 {
                    return x
                }
            }
        }
        return -1
    }
    let y = f()
    if y != 3 {
        t.common.errorf("Expected y=3, got y=%d\n", y)
    }
}

export function bug70035(s1: [string], s2: [string], s3: [string]) -> string {
    let mutable c1: string = ""
    for v1 in slices::values(s1) {
        let mutable c2: string = ""
        for v2 in slices::values(s2) {
            let mutable c3: string = ""
            for v3 in slices::values(s3) {
                c3 = c3 + v3
            }
            c2 = c2 + v2 + c3
        }
        c1 = c1 + v1 + c2
    }
    return c1
}

export function test70035(mutable t: &testing::T) {
    let got = bug70035(["1", "2", "3"], ["a", "b", "c"], ["A", "B", "C"])
    let want = "1aABCbABCcABC2aABCbABCcABC3aABCbABCcABC"
    if got != want {
        t.common.errorf("got %v, want %v", got, want)
    }
}
