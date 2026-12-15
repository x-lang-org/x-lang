// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import runtime
import sync.atomic
import testing

export type Seq2<T1, T2> = (yield: (T1, T2) -> boolean) -> unit

// ofSliceIndex returns a Seq over the elements of s. It is equivalent
// to range s, except that it splits s into two halves and iterates
// in two separate goroutines.  This is racy if yield is racy, and yield
// will be racy if it contains an early exit.
function of_slice_index<T, S: [T]>(mutable s: S) -> Seq2<integer, T> {
    return function(mutable yield: (integer, T) -> boolean) {
        let mutable c = Channel<boolean>::new(2)
        let mutable done: atomic::Bool = atomic::Bool {}
        concurrently { function() {
                {
                    let mutable i = 0
                    while i < (s.length() / 2) {
                        if not done.load() and not yield(i, s[i]) {
                            done.store(true)
                            c.send(false)
                        }
                        i += 1
                    }
                }
                c.send(true)
            }() }
        concurrently { function() {
                {
                    let mutable i_1 = s.length() / 2
                    while i_1 < s.length() {
                        if not done.load() and not yield(i_1, s[i_1]) {
                            done.store(true)
                            c.send(false)
                        }
                        i_1 += 1
                    }
                }
                c.send(true)
                return
            }() }
        if not c.receive() {
            return
        }
        c.receive()
    }
}

// foo is racy, or not, depending on the value of v
// (0-4 == racy, otherwise, not racy).
function foo(mutable v: integer) -> int64 {
    let mutable asum: atomic::Int64 = atomic::Int64 {}
    for (i, x) in of_slice_index(([int64]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }) {
        if (i % 5) == v {
            break
        }
        asum.add(x)
        runtime::gosched()
    }
    return 100 + asum.load()
}

// TestRaceRangeFuncIterator races because x%5 can be equal to 4,
// therefore foo can early exit.
export function test_race_range_func_iterator(mutable t: &testing::T) {
    t.skip("#72925: uncaught panic ends tests")
    let mutable x = foo(4)
    t.logf("foo(4)=%d", x)
}

// TestNoRaceRangeFuncIterator does not race because x%5 is never 5,
// therefore foo's loop will not exit early, and this it will not race.
export function test_no_race_range_func_iterator(mutable t: &testing::T) {
    t.skip("#72925: unexpected data race")
    let mutable x = foo(5)
    t.logf("foo(5)=%d", x)
}
