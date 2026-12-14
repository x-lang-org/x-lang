// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/slices/iter_test.go
module slices_test

import iter
import math.rand.v2 as rand
import slices as .
import testing

export function test_all(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size < 10 {
            let mutable s: [integer] = nil
            for i in 0..<size {
                s = s.appending(i)
            }
            let mutable ei = 0
            let mutable ev = 0
            let mutable cnt = 0
            for (i, v) in all(s) {
                if i != ei or v != ev {
                    t.common.errorf("at iteration %d got %d, %d want %d, %d", cnt, i, v, ei, ev)
                }
                ei += 1
                ev += 1
                cnt += 1
            }
            if cnt != size {
                t.common.errorf("read %d values expected %d", cnt, size)
            }
            size += 1
        }
    }
}

export function test_backward(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size < 10 {
            let mutable s: [integer] = nil
            for i in 0..<size {
                s = s.appending(i)
            }
            let mutable ei = size - 1
            let mutable ev = size - 1
            let mutable cnt = 0
            for (i, v) in backward(s) {
                if i != ei or v != ev {
                    t.common.errorf("at iteration %d got %d, %d want %d, %d", cnt, i, v, ei, ev)
                }
                ei -= 1
                ev -= 1
                cnt += 1
            }
            if cnt != size {
                t.common.errorf("read %d values expected %d", cnt, size)
            }
            size += 1
        }
    }
}

export function test_values(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size < 10 {
            let mutable s: [integer] = nil
            for i in 0..<size {
                s = s.appending(i)
            }
            let mutable ev = 0
            let mutable cnt = 0
            for v in values(s) {
                if v != ev {
                    t.common.errorf("at iteration %d got %d want %d", cnt, v, ev)
                }
                ev += 1
                cnt += 1
            }
            if cnt != size {
                t.common.errorf("read %d values expected %d", cnt, size)
            }
            size += 1
        }
    }
}

function test_seq(yield: (integer) -> boolean) {
    {
        let mutable i = 0
        while i < 10 {
            if not yield(i) {
                return
            }
            i += 2
        }
    }
}

let test_seq_result = [0, 2, 4, 6, 8]

export function test_append_seq(mutable t: &testing::T) {
    let s = append_seq([1, 2], test_seq)
    let want = [1, 2].extend(test_seq_result)
    if not equal(s, want) {
        t.common.errorf("got %v, want %v", s, want)
    }
}

export function test_collect(mutable t: &testing::T) {
    let s = collect(test_seq)
    let want = test_seq_result
    if not equal(s, want) {
        t.common.errorf("got %v, want %v", s, want)
    }
}

let iter_tests: [[string]] = [nil, ["a"], ["a", "b"], ["b", "a"], strs[..]]

export function test_values_append_seq(mutable t: &testing::T) {
    for prefix in iter_tests {
        for s in iter_tests {
            let got = append_seq(prefix, values(s))
            let want = prefix.extend(s)
            if not equal(got, want) {
                t.common.errorf("AppendSeq(%v, Values(%v)) == %v, want %v", prefix, s, got, want)
            }
        }
    }
}

export function test_values_collect(mutable t: &testing::T) {
    for s in iter_tests {
        let got = collect(values(s))
        if not equal(got, s) {
            t.common.errorf("Collect(Values(%v)) == %v, want %v", s, got, s)
        }
    }
}

export function test_sorted(mutable t: &testing::T) {
    let s = sorted(values(ints[..]))
    if not is_sorted(s) {
        t.common.errorf("sorted %v", ints)
        t.common.errorf("   got %v", s)
    }
}

export function test_sorted_func(mutable t: &testing::T) {
    let s = sorted_func(values(ints[..]), function(a: integer, b: integer) -> integer {
        return a - b
    })
    if not is_sorted(s) {
        t.common.errorf("sorted %v", ints)
        t.common.errorf("   got %v", s)
    }
}

export function test_sorted_stable_func(mutable t: &testing::T) {
    let n = 1000
    let m = 100
    let mutable data = IntPairs::with_length(n)
    for i in 0..<data.length() {
        data[i].a = rand::int_n(m)
    }
    data.init_b()
    let mutable s = sorted_stable_func(values(data), int_pair_cmp) as IntPairs
    if not is_sorted_func(s, int_pair_cmp) {
        t.common.errorf("SortedStableFunc didn't sort %d ints", n)
    }
    if not s.in_order(false) {
        t.common.errorf("SortedStableFunc wasn't stable on %d ints", n)
    }
    let iter_val = function(seq: iter::Seq2<integer, IntPair>) -> iter::Seq<IntPair> {
        return function(yield: (IntPair) -> boolean) {
            for (_, v) in seq {
                if not yield(v) {
                    return
                }
            }
        }
    }
    s = sorted_stable_func(iter_val(backward(data)), int_pair_cmp) as IntPairs
    if not is_sorted_func(s, int_pair_cmp) {
        t.common.errorf("SortedStableFunc didn't sort %d reverse ints", n)
    }
    if not s.in_order(true) {
        t.common.errorf("SortedStableFunc wasn't stable on %d reverse ints", n)
    }
}

export function test_chunk(mutable t: &testing::T) {
    let cases: [struct { name: string, s: [integer], n: integer, chunks: [[integer]] }] = [struct { name: string, s: [integer], n: integer, chunks: [[integer]] } { name: "nil", s: nil, n: 1, chunks: nil }, struct { name: string, s: [integer], n: integer, chunks: [[integer]] } { name: "empty", s: [], n: 1, chunks: nil }, struct { name: string, s: [integer], n: integer, chunks: [[integer]] } {
        name: "short",
        s: [1, 2],
        n: 3,
        chunks: [[1, 2]],
    }, struct { name: string, s: [integer], n: integer, chunks: [[integer]] } {
        name: "one",
        s: [1, 2],
        n: 2,
        chunks: [[1, 2]],
    }, struct { name: string, s: [integer], n: integer, chunks: [[integer]] } {
        name: "even",
        s: [1, 2, 3, 4],
        n: 2,
        chunks: [[1, 2], [3, 4]],
    }, struct { name: string, s: [integer], n: integer, chunks: [[integer]] } {
        name: "odd",
        s: [1, 2, 3, 4, 5],
        n: 2,
        chunks: [[1, 2], [3, 4], [5]],
    }]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable chunks: [[integer]] = nil
            for c in chunk(tc.s, tc.n) {
                chunks = chunks.appending(c)
            }
            if not chunk_equal(chunks, tc.chunks) {
                t.common.errorf("Chunk(%v, %d) = %v, want %v", tc.s, tc.n, chunks, tc.chunks)
            }
            if chunks.length() == 0 {
                return
            }
            let s = clone(tc.s)
            chunks[0] = chunks[0].appending(-1)
            if not equal(s, tc.s) {
                t.common.errorf("slice was clobbered: %v, want %v", s, tc.s)
            }
        })
    }
}

export function test_chunk_panics(mutable t: &testing::T) {
    for test in [struct { name: string, x: [struct {}], n: integer } { name: "cannot be less than 1", x: ([struct {}])::with_length(0), n: 0 }] {
        if not panics(function() {
            _ = chunk(test.x, test.n)
        }) {
            t.common.errorf("Chunk %s: got no panic, want panic", test.name)
        }
    }
}

export function test_chunk_range(mutable t: &testing::T) {
    let mutable got: [[integer]] = nil
    for c in chunk([1, 2, 3, 4, -100], 2) {
        if got.length() == 2 {
            break
        }
        got = got.appending(c)
    }
    {
        let want: [[integer]] = [[1, 2], [3, 4]]
        if not chunk_equal(got, want) {
            t.common.errorf("Chunk iteration did not stop, got %v, want %v", got, want)
        }
    }
}

function chunk_equal<Slice: [E], E: Comparable>(s1: [Slice], s2: [Slice]) -> boolean {
    return equal_func(s1, s2, equal<Slice>)
}
