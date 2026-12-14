// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/liveness/intervals_test.go
module liveness

import flag
import fmt
import math.rand
import os
import sort
import testing

export function test_main(mutable m: &testing::M) {
    flag::parse()
    os::exit(m.run())
}

export function test_make_and_print(mutable t: &testing::T) {
    let testcases: [struct { inp: [integer], exp: string, err: boolean }] = [
        struct { inp: [integer], exp: string, err: boolean } { inp: [0, 1, 2, 3], exp: "[0,1) [2,3)" },
        struct { inp: [integer], exp: string, err: boolean } { inp: [0, 1, 1, 2], exp: "[0,1) [1,2)" },
        struct { inp: [integer], exp: string, err: boolean } { inp: [0], err: true, exp: "odd number of elems 1" },
        struct { inp: [integer], exp: string, err: boolean } { inp: [0, 0], err: true, exp: "bad range elem 0:0, en<=st" },
        struct { inp: [integer], exp: string, err: boolean } { inp: [0, 9, 3, 12], err: true, exp: "bad range elem 3:12 overlaps prev 0:9" },
        struct { inp: [integer], exp: string, err: boolean } { inp: [10, 11, 3, 4], err: true, exp: "range start not ordered 3:4 less than prev 10:11" }
    ]
    for (k, tc) in testcases {
        let (mutable is, err) = make_intervals(tc.inp...)
        let want = tc.exp
        if err != nil {
            if not tc.err {
                t.common.fatalf("unexpected error on tc:%d %+v -> %v", k, tc.inp, err)
            } else {
                let got = fmt::sprintf("%v", err)
                if got != want {
                    t.common.fatalf("bad error on tc:%d %+v got %q want %q", k, tc.inp, got, want)
                }
            }
            continue
        } else if tc.err {
            t.common.fatalf("missing error on tc:%d %+v return was %q", k, tc.inp, is.string())
        }
        let got = is.string()
        if got != want {
            t.common.fatalf("exp mismatch on tc:%d %+v got %q want %q", k, tc.inp, got, want)
        }
    }
}

export function test_interval_overlap(mutable t: &testing::T) {
    let testcases: [struct { i1: Interval, i2: Interval, exp: boolean }] = [struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 0, en: 1 }, i2: Interval { st: 0, en: 1 }, exp: true }, struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 0, en: 1 }, i2: Interval { st: 1, en: 2 }, exp: false }, struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 9, en: 10 }, i2: Interval { st: 1, en: 2 }, exp: false }, struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 0, en: 10 }, i2: Interval { st: 5, en: 6 }, exp: true }]
    for tc in testcases {
        let want = tc.exp
        let got = tc.i1.overlaps(tc.i2)
        if want != got {
            t.common.fatalf("Overlaps([%d,%d), [%d,%d)): got %v want %v", tc.i1.st, tc.i1.en, tc.i2.st, tc.i2.en, got, want)
        }
    }
}

export function test_interval_adjacent(mutable t: &testing::T) {
    let testcases: [struct { i1: Interval, i2: Interval, exp: boolean }] = [struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 0, en: 1 }, i2: Interval { st: 0, en: 1 }, exp: false }, struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 0, en: 1 }, i2: Interval { st: 1, en: 2 }, exp: true }, struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 1, en: 2 }, i2: Interval { st: 0, en: 1 }, exp: true }, struct { i1: Interval, i2: Interval, exp: boolean } { i1: Interval { st: 0, en: 10 }, i2: Interval { st: 0, en: 3 }, exp: false }]
    for (k, tc) in testcases {
        let want = tc.exp
        let got = tc.i1.adjacent(tc.i2)
        if want != got {
            t.common.fatalf("tc=%d adjacent([%d,%d), [%d,%d)): got %v want %v", k, tc.i1.st, tc.i1.en, tc.i2.st, tc.i2.en, got, want)
        }
    }
}

export function test_interval_merge(mutable t: &testing::T) {
    let testcases: [struct { i1: Interval, i2: Interval, exp: Interval, err: boolean }] = [struct { i1: Interval, i2: Interval, exp: Interval, err: boolean } { i1: Interval { st: 0, en: 1 }, i2: Interval { st: 2, en: 3 }, err: true }, struct { i1: Interval, i2: Interval, exp: Interval, err: boolean } {
        i1: Interval { st: 0, en: 1 },
        i2: Interval { st: 0, en: 1 },
        exp: Interval { st: 0, en: 1 },
        err: false,
    }, struct { i1: Interval, i2: Interval, exp: Interval, err: boolean } {
        i1: Interval { st: 0, en: 1 },
        i2: Interval { st: 1, en: 2 },
        exp: Interval { st: 0, en: 2 },
        err: false,
    }, struct { i1: Interval, i2: Interval, exp: Interval, err: boolean } {
        i1: Interval { st: 0, en: 5 },
        i2: Interval { st: 3, en: 10 },
        exp: Interval { st: 0, en: 10 },
        err: false,
    }, struct { i1: Interval, i2: Interval, exp: Interval, err: boolean } {
        i1: Interval { st: 9, en: 15 },
        i2: Interval { st: 3, en: 11 },
        exp: Interval { st: 3, en: 15 },
        err: false,
    }]
    for (k, tc) in testcases {
        let mutable dst = Interval {}
        let mutable dstp = &dst
        dst = tc.i1
        let err = dstp.merge_into(tc.i2)
        if (err != nil) != tc.err {
            t.common.fatalf("tc=%d MergeInto([%d,%d) <= [%d,%d)): got err=%v want err=%v", k, tc.i1.st, tc.i1.en, tc.i2.st, tc.i2.en, err, tc.err)
        }
        if err != nil {
            continue
        }
        let want = tc.exp.string()
        let got = dst.string()
        if want != got {
            t.common.fatalf("tc=%d MergeInto([%d,%d) <= [%d,%d)): got %v want %v", k, tc.i1.st, tc.i1.en, tc.i2.st, tc.i2.en, got, want)
        }
    }
}

export function test_intervals_overlap(mutable t: &testing::T) {
    let testcases: [struct { inp1: [integer], inp2: [integer], exp: boolean }] = [
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [], inp2: [1, 2], exp: false },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [9, 10], inp2: [], exp: false },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [1, 2], inp2: [2, 3], exp: false },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [2, 3], inp2: [1, 2], exp: false },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [1, 2, 3, 4], inp2: [2, 3, 5, 6], exp: false },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [2, 3, 5, 6], inp2: [1, 2, 3, 4], exp: false },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [1, 3], inp2: [2, 9, 10, 11], exp: true },
        struct { inp1: [integer], inp2: [integer], exp: boolean } { inp1: [18, 29], inp2: [2, 9, 10, 19], exp: true }
    ]
    for (k, tc) in testcases {
        let (is1, err1) = make_intervals(tc.inp1...)
        if err1 != nil {
            t.common.fatalf("unexpected error on tc:%d %+v: %v", k, tc.inp1, err1)
        }
        let (is2, err2) = make_intervals(tc.inp2...)
        if err2 != nil {
            t.common.fatalf("unexpected error on tc:%d %+v: %v", k, tc.inp2, err2)
        }
        let got = is1.overlaps(is2)
        let want = tc.exp
        if got != want {
            t.common.fatalf("overlaps mismatch on tc:%d %+v %+v got %v want %v", k, tc.inp1, tc.inp2, got, want)
        }
    }
}

let seedflag = flag::int64("seed", 101, "Random seed")

let trialsflag = flag::int64("trials", 10000, "Number of trials")

let segsflag = flag::int64("segs", 4, "Max segments within interval")

let limitflag = flag::int64("limit", 20, "Limit of interval max end")

export function test_random_intervals_overlap(mutable t: &testing::T) {
    rand::seed(*seedflag)
    let mk = function() -> Intervals {
        let vals = rand::perm((*limitflag) as integer)
        let segs = rand::intn((*segsflag) as integer)
        let picked = vals[..<segs * 2]
        sort::ints(picked)
        let (ii, err) = make_intervals(picked...)
        if err != nil {
            t.common.fatalf("makeIntervals(%+v) returns err %v", picked, err)
        }
        return ii
    }
    let brute = function(i1: Intervals, i2: Intervals) -> boolean {
        for i in 0..<i1.length() {
            for j in 0..<i2.length() {
                if i1[i].overlaps(i2[j]) {
                    return true
                }
            }
        }
        return false
    }
    {
        let mutable k: int64 = 0
        while k < *trialsflag {
            let i1 = mk()
            let i2 = mk()
            let got = i1.overlaps(i2)
            let want = brute(i1, i2)
            if got != want {
                t.common.fatalf("overlap mismatch on t:%d %v %v got %v want %v", k, i1, i2, got, want)
            }
            k += 1
        }
    }
}

export function test_intervals_merge(mutable t: &testing::T) {
    let testcases: [struct { inp1: [integer], inp2: [integer], exp: [integer] }] = [
        struct { inp1: [integer], inp2: [integer], exp: [integer] } { inp1: [], inp2: [1, 2], exp: [1, 2] },
        struct { inp1: [integer], inp2: [integer], exp: [integer] } { inp1: [1, 2], inp2: [], exp: [1, 2] },
        struct { inp1: [integer], inp2: [integer], exp: [integer] } { inp1: [1, 2], inp2: [2, 3], exp: [1, 3] },
        struct { inp1: [integer], inp2: [integer], exp: [integer] } { inp1: [1, 5], inp2: [2, 10], exp: [1, 10] },
        struct { inp1: [integer], inp2: [integer], exp: [integer] } { inp1: [1, 2], inp2: [11, 12], exp: [1, 2, 11, 12] },
        struct { inp1: [integer], inp2: [integer], exp: [integer] } { inp1: [1, 2, 3, 4, 5, 6], inp2: [2, 3, 4, 5, 6, 7], exp: [1, 7] }
    ]
    for (k, tc) in testcases {
        let (is1, err1) = make_intervals(tc.inp1...)
        if err1 != nil {
            t.common.fatalf("unexpected error on tc:%d %+v: %v", k, tc.inp1, err1)
        }
        let (is2, err2) = make_intervals(tc.inp2...)
        if err2 != nil {
            t.common.fatalf("unexpected error on tc:%d %+v: %v", k, tc.inp2, err2)
        }
        let mutable m = is1.merge(is2)
        let (mutable wis, werr) = make_intervals(tc.exp...)
        if werr != nil {
            t.common.fatalf("unexpected error on tc:%d %+v: %v", k, tc.exp, werr)
        }
        let want = wis.string()
        let got = m.string()
        if want != got {
            t.common.fatalf("k=%d Merge(%s, %s): got %v want %v", k, is1, is2, m, want)
        }
    }
}

export function test_builder(mutable t: &testing::T) {
    struct PosLiveKill {
        pos: integer,
        becomes_live: boolean,
        is_kill: boolean,
    }
    let testcases: [struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean }] = [struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean } { inp: [PosLiveKill { pos: 10, becomes_live: true }, PosLiveKill { pos: 18, is_kill: true }], aerr: true }, struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean } { inp: [PosLiveKill { pos: -1, becomes_live: true }], aerr: true }, struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean } { exp: nil }, struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean } { inp: [PosLiveKill { pos: 10, becomes_live: true }, PosLiveKill { pos: 9, is_kill: true }], exp: [10, 11] }, struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean } { inp: [
        PosLiveKill { pos: 11, becomes_live: true }, PosLiveKill { pos: 10, becomes_live: true },
        PosLiveKill { pos: 9, is_kill: true }, PosLiveKill { pos: 4, becomes_live: true },
        PosLiveKill { pos: 1, is_kill: true }
    ], exp: [2, 5, 10, 12] }, struct { inp: [PosLiveKill], exp: [integer], aerr: boolean, ferr: boolean } { inp: [
        PosLiveKill { pos: 20, is_kill: true }, PosLiveKill { pos: 19, is_kill: true },
        PosLiveKill { pos: 17, becomes_live: true }, PosLiveKill { pos: 14, becomes_live: true },
        PosLiveKill { pos: 10, is_kill: true }, PosLiveKill { pos: 4, becomes_live: true },
        PosLiveKill { pos: 0, is_kill: true }
    ], exp: [1, 5, 11, 18] }]
    for (k, tc) in testcases {
        let mutable c = IntervalsBuilder {}
        let mutable aerr: Error = nil
        for event in tc.inp {
            if event.becomes_live {
                {
                    let err = c.live(event.pos)
                    if err != nil {
                        aerr = err
                        break
                    }
                }
            }
            if event.is_kill {
                {
                    let err = c.kill(event.pos)
                    if err != nil {
                        aerr = err
                        break
                    }
                }
            }
        }
        if (aerr != nil) != tc.aerr {
            t.common.fatalf("k=%d add err mismatch: tc.aerr:%v aerr!=nil:%v", k, tc.aerr, aerr != nil)
        }
        if tc.aerr {
            continue
        }
        let (mutable ii, ferr) = c.finish()
        if ferr != nil {
            if tc.ferr {
                continue
            }
            t.common.fatalf("h=%d finish err mismatch: tc.ferr:%v ferr!=nil:%v", k, tc.ferr, ferr != nil)
        }
        let got = ii.string()
        let (mutable wis, werr) = make_intervals(tc.exp...)
        if werr != nil {
            t.common.fatalf("unexpected error on tc:%d %+v: %v", k, tc.exp, werr)
        }
        let want = wis.string()
        if want != got {
            t.common.fatalf("k=%d Ctor test: got %v want %v", k, got, want)
        }
    }
}

// make_intervals constructs an Intervals object from the start/end
// sequence in nums, expected to be of the form
// s1,en1,st2,en2,...,stk,enk. Used only for unit testing.
function make_intervals(nums: [integer]...) -> (Intervals, Error) {
    let mutable r: Intervals = nil
    if nums.length() & 1 != 0 {
        return (r, fmt::errorf("odd number of elems %d", nums.length()))
    }
    {
        let mutable i = 0
        while i < nums.length() {
            let st = nums[i]
            let en = nums[i + 1]
            r = r.appending(Interval { st: st, en: en })
            i += 2
        }
    }
    return (r, check(r))
}
