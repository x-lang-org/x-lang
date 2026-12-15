// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/liveness/intervals.x
module liveness

import fmt
import os
import slices
import strings

const DEBUGTRACE = false

// Interval hols the range [st,en).
export struct Interval {
    st: integer,
    en: integer,
}

// Intervals is a sequence of sorted, disjoint intervals.
export type Intervals = [Interval]

export function (i: Interval).string() -> string {
    return fmt::sprintf("[%d,%d)", i.st, i.en)
}

// TEMPORARY until bootstrap version catches up.
function imin(i: integer, j: integer) -> integer {
    if i < j {
        return i
    }
    return j
}

// TEMPORARY until bootstrap version catches up.
function imax(i: integer, j: integer) -> integer {
    if i > j {
        return i
    }
    return j
}

// Interval.overlaps returns true if here is any overlap between i and i2.
export function (i: Interval).overlaps(i2: Interval) -> boolean {
    return imin(i.en, i2.en) - imax(i.st, i2.st) > 0
}

// Interval.adjacent returns true if the start of one interval is equal to the
// end of another interval (e.g. they represent consecutive ranges).
function (i1: Interval).adjacent(i2: Interval) -> boolean {
    return i1.en == i2.st or i2.en == i1.st
}

// Interval.merge_into merges interval i2 into i1. This version happens to
// require that the two intervals either overlap or are adjacent.
export function (mutable i1: &Interval).merge_into(i2: Interval) -> Error {
    if not i1.overlaps(i2) and not i1.adjacent(i2) {
        return fmt::errorf("merge method invoked on non-overlapping/non-adjacent")
    }
    i1.st = imin(i1.st, i2.st)
    i1.en = imax(i1.en, i2.en)
    return nil
}

// IntervalsBuilder is a helper for constructing intervals based on
// live dataflow sets for a series of BBs where we're making a
// backwards pass over each BB looking for uses and kills. The
// expected use case is:
// - invoke MakeIntervalsBuilder to create a new object "b"
// - series of calls to b.Live/b.Kill based on a backwards reverse layout
// order scan over instructions
// - invoke b.Finish() to produce final set
// See the Live method comment for an IR example.
export struct IntervalsBuilder {
    s: Intervals,
    lidx: integer,
}

function (c: &IntervalsBuilder).last() -> integer {
    return c.lidx - 1
}

function (mutable c: &IntervalsBuilder).set_last(x: integer) {
    c.lidx = x + 1
}

export function (c: &IntervalsBuilder).finish() -> (Intervals, Error) {
    slices::reverse(c.s)
    {
        let err = check(c.s)
        if err != nil {
            return (Intervals::with_length(0), err)
        }
    }
    let r = c.s
    return (r, nil)
}

// IntervalsBuilder.live method should be invoked on instruction at position p if instr
// contains an upwards-exposed use of a resource. See the example in
// the comment at the beginning of this file for an example.
export function (mutable c: &IntervalsBuilder).live(pos: integer) -> Error {
    if pos < 0 {
        return fmt::errorf("bad pos, negative")
    }
    if c.last() == -1 {
        c.set_last(pos)
        if DEBUGTRACE {
            fmt::fprintf(os::stderr, "=-= begin lifetime at pos=%d\n", pos)
        }
        c.s = c.s.appending(Interval { st: pos, en: pos + 1 })
        return nil
    }
    if pos >= c.last() {
        return fmt::errorf("pos not decreasing")
    }
    c.s[c.s.length() - 1].st = pos
    c.set_last(pos)
    return nil
}

// IntervalsBuilder.kill method should be invoked on instruction at position p if instr
// should be treated as having a kill (lifetime end) for the
// resource. See the example in the comment at the beginning of this
// file for an example. Note that if we see a kill at position K for a
// resource currently live since J, this will result in a lifetime
// segment of [K+1,J+1), the assumption being that the first live
// instruction will be the one after the kill position, not the kill
// position itself.
export function (mutable c: &IntervalsBuilder).kill(pos: integer) -> Error {
    if pos < 0 {
        return fmt::errorf("bad pos, negative")
    }
    if c.last() == -1 {
        return nil
    }
    if pos >= c.last() {
        return fmt::errorf("pos not decreasing")
    }
    c.s[c.s.length() - 1].st = pos + 1
    c.set_last(-1)
    if DEBUGTRACE {
        fmt::fprintf(os::stderr, "=-= term lifetime at pos=%d\n", pos)
    }
    return nil
}

// check examines the intervals in "is" to try to find internal
// inconsistencies or problems.
function check(is: Intervals) -> Error {
    {
        let mutable i = 0
        while i < is.length() {
            let st = is[i].st
            let en = is[i].en
            if en <= st {
                return fmt::errorf("bad range elem %d:%d, en<=st", st, en)
            }
            if i == 0 {
                i += 1
                continue
            }
            let pst = is[i - 1].st
            let pen = is[i - 1].en
            if pst >= st {
                return fmt::errorf("range start not ordered %d:%d less than prev %d:%d", st, en, pst, pen)
            }
            if pen > st {
                return fmt::errorf("bad range elem %d:%d overlaps prev %d:%d", st, en, pst, pen)
            }
            i += 1
        }
    }
    return nil
}

export function (is: &Intervals).string() -> string {
    let mutable sb = strings::Builder {}
    for i in 0..<(*is).length() {
        if i != 0 {
            sb.write_string(" ")
        }
        sb.write_string((*is)[i].string())
    }
    return sb.string()
}

// IntWithIdx holds an interval i and an index pairIndex storing i's
// position (either 0 or 1) within some previously specified interval
// pair <I1,I2>; a pairIndex of -1 is used to signal "end of
// iteration". Used for Intervals operations, not expected to be
// exported.
struct IntWithIdx {
    i: Interval,
    pair_index: integer,
}

function (iwi: IntWithIdx).done() -> boolean {
    return iwi.pair_index == -1
}

// PairVisitor provides a way to visit (iterate through) each interval
// within a pair of Intervals in order of increasing start time. Expected
// usage model:
// func example(i1, i2 Intervals) {
// var pairVisitor pv
// cur := pv.init(i1, i2);
// for !cur.done() {
// fmt.Printf("interval %s from i%d", cur.i.String(), cur.pairIndex+1)
// cur = pv.nxt()
// }
// }
// Used internally for Intervals operations, not expected to be exported.
struct PairVisitor {
    cur: IntWithIdx,
    i1pos: integer,
    i2pos: integer,
    i1: Intervals,
    i2: Intervals,
}

// PairVisitor.init initializes a pairVisitor for the specified pair of intervals
// i1 and i2 and returns an intWithIdx object that points to the first
// interval by start position within i1/i2.
function (mutable pv: &PairVisitor).init(i1: Intervals, i2: Intervals) -> IntWithIdx {
    (pv.i1, pv.i2) = (i1, i2)
    pv.cur = pv.sel()
    return pv.cur
}

// PairVisitor.nxt advances the pairVisitor to the next interval by starting
// position within the pair, returning an intWithIdx that describes
// the interval.
function (mutable pv: &PairVisitor).nxt() -> IntWithIdx {
    if pv.cur.pair_index == 0 {
        pv.i1pos += 1
    } else {
        pv.i2pos += 1
    }
    pv.cur = pv.sel()
    return pv.cur
}

// PairVisitor.sel is a helper function used by 'init' and 'nxt' above; it selects
// the earlier of the two intervals at the current positions within i1
// and i2, or a degenerate (pairIndex -1) intWithIdx if we have no
// more intervals to visit.
function (pv: &PairVisitor).sel() -> IntWithIdx {
    let mutable c1 = IntWithIdx {}
    let mutable c2 = IntWithIdx {}
    if pv.i1pos >= pv.i1.length() {
        c1.pair_index = -1
    } else {
        c1 = IntWithIdx { i: pv.i1[pv.i1pos], pair_index: 0 }
    }
    if pv.i2pos >= pv.i2.length() {
        c2.pair_index = -1
    } else {
        c2 = IntWithIdx { i: pv.i2[pv.i2pos], pair_index: 1 }
    }
    if c1.pair_index == -1 {
        return c2
    }
    if c2.pair_index == -1 {
        return c1
    }
    if c1.i.st <= c2.i.st {
        return c1
    }
    return c2
}

// Intervals.overlaps returns whether any of the component ranges in is overlaps
// with some range in is2.
export function (is: Intervals).overlaps(is2: Intervals) -> boolean {
    if is.length() == 0 or is2.length() == 0 {
        return false
    }
    let li = is.length()
    let li2 = is2.length()
    if is[li - 1].en <= is2[0].st or is[0].st >= is2[li2 - 1].en {
        return false
    }
    let mutable pv = PairVisitor {}
    let mutable first = pv.init(is, is2)
    loop {
        let second = pv.nxt()
        if second.done() {
            break
        }
        if first.pair_index == second.pair_index {
            first = second
            continue
        }
        if first.i.overlaps(second.i) {
            return true
        }
        first = second
    }
    return false
}

// Intervals.merge combines the intervals from "is" and "is2" and returns
// a new Intervals object containing all combined ranges from the
// two inputs.
export function (is: Intervals).merge(is2: Intervals) -> Intervals {
    if is.length() == 0 {
        return is2
    } else if is2.length() == 0 {
        return is
    }
    let mutable ret: Intervals = nil
    let mutable pv = PairVisitor {}
    let mutable cur = pv.init(is, is2)
    loop {
        let second = pv.nxt()
        if second.done() {
            break
        }
        if not cur.i.overlaps(second.i) and not cur.i.adjacent(second.i) {
            ret = ret.appending(cur.i)
            cur = second
            continue
        }
        cur.i.merge_into(second.i)
    }
    ret = ret.appending(cur.i)
    return ret
}
