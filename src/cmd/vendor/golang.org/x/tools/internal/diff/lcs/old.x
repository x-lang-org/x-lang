// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/lcs/old.go
module lcs

import fmt

// A Diff is a replacement of a portion of A by a portion of B.
export struct Diff {
    export start: integer,
    export end: integer,
    export repl_start: integer,
    export repl_end: integer,
}

// diff_bytes returns the differences between two byte sequences.
// It does not respect character boundaries.
export function diff_bytes(a: [byte], b: [byte]) -> [Diff] {
    return diff(BytesSeqs { a: a, b: b })
}

// diff_runes returns the differences between two character sequences.
export function diff_runes(a: [character], b: [character]) -> [Diff] {
    return diff(RunesSeqs { a: a, b: b })
}

// diff_lines returns the differences between two string sequences.
export function diff_lines(a: [string], b: [string]) -> [Diff] {
    return diff(LinesSeqs { a: a, b: b })
}

// A limit on how deeply the LCS algorithm should search. The value is just a guess.
let max_diffs = 100

function diff(seqs: Sequences) -> [Diff] {
    let (diff, _) = compute(seqs, twosided, max_diffs / 2)
    return diff
}

// compute computes the list of differences between two sequences,
// along with the LCS. It is exercised directly by tests.
// The algorithm is one of {forward, backward, twosided}.
function compute(seqs: Sequences, algo: (&EditGraph) -> Lcs, mutable limit: integer) -> ([Diff], Lcs) {
    if limit <= 0 {
        limit = 1 << 25
    }
    let (alen, blen) = seqs.lengths()
    let g = &EditGraph {
        seqs: seqs,
        vf: newtriang(limit),
        vb: newtriang(limit),
        limit: limit,
        ux: alen,
        uy: blen,
        delta: alen - blen,
    }
    let lcs = algo(g)
    let diffs = lcs.to_diffs(alen, blen)
    return (diffs, lcs)
}

// EditGraph carries the information for computing the lcs of two sequences.
struct EditGraph {
    seqs: Sequences,
    vf: Label,
    vb: Label,
    limit: integer,
    lx: integer,
    ly: integer,
    ux: integer,
    uy: integer,
    delta: integer,
}

// Lcs.to_diffs converts an LCS to a list of edits.
function (lcs: Lcs).to_diffs(alen: integer, blen: integer) -> [Diff] {
    let mutable diffs: [Diff] = nil
    let mutable pa: integer = 0
    let mutable pb: integer = 0
    for l in lcs {
        if pa < l.x or pb < l.y {
            diffs = diffs.appending(Diff { start: pa, end: l.x, repl_start: pb, repl_end: l.y })
        }
        pa = l.x + l.len
        pb = l.y + l.len
    }
    if pa < alen or pb < blen {
        diffs = diffs.appending(Diff { start: pa, end: alen, repl_start: pb, repl_end: blen })
    }
    return diffs
}

// EditGraph.fdone decides if the forward path has reached the upper right
// corner of the rectangle. If so, it also returns the computed lcs.
function (mutable e: &EditGraph).fdone(d: integer, k: integer) -> (boolean, Lcs) {
    let x = e.vf.get(d, k)
    let y = x - k
    if x == e.ux and y == e.uy {
        return (true, e.forwardlcs(d, k))
    }
    return (false, nil)
}

// run the forward algorithm, until success or up to the limit on D.
function forward(mutable e: &EditGraph) -> Lcs {
    e.set_forward(0, 0, e.lx)
    {
        let (ok, ans) = e.fdone(0, 0)
        if ok {
            return ans
        }
    }
    for d in 0..<e.limit {
        e.set_forward(d + 1, -(d + 1), e.get_forward(d, -d))
        {
            let (ok, ans) = e.fdone(d + 1, -(d + 1))
            if ok {
                return ans
            }
        }
        e.set_forward(d + 1, d + 1, e.get_forward(d, d) + 1)
        {
            let (ok, ans) = e.fdone(d + 1, d + 1)
            if ok {
                return ans
            }
        }
        {
            let mutable k = -d + 1
            while k <= d - 1 {
                let lookv = e.look_forward(k, e.get_forward(d, k - 1) + 1)
                let lookh = e.look_forward(k, e.get_forward(d, k + 1))
                if lookv > lookh {
                    e.set_forward(d + 1, k, lookv)
                } else {
                    e.set_forward(d + 1, k, lookh)
                }
                {
                    let (ok, ans) = e.fdone(d + 1, k)
                    if ok {
                        return ans
                    }
                }
                k += 2
            }
        }
    }
    let mutable kmax = -e.limit - 1
    let mutable diagmax = -1
    {
        let mutable k = -e.limit
        while k <= e.limit {
            let x = e.get_forward(e.limit, k)
            let y = x - k
            if x + y > diagmax and x <= e.ux and y <= e.uy {
                (diagmax, kmax) = (x + y, k)
            }
            k += 2
        }
    }
    return e.forwardlcs(e.limit, kmax)
}

// recover the lcs by backtracking from the farthest point reached
function (mutable e: &EditGraph).forwardlcs(mutable d: integer, mutable k: integer) -> Lcs {
    let mutable ans: Lcs = nil
    {
        let mutable x = e.get_forward(d, k)
        while x != 0 or x - k != 0 {
            if ok(d - 1, k - 1) and x - 1 == e.get_forward(d - 1, k - 1) {
                (d, k, x) = (d - 1, k - 1, x - 1)
                continue
            } else if ok(d - 1, k + 1) and x == e.get_forward(d - 1, k + 1) {
                (d, k) = (d - 1, k + 1)
                continue
            }
            let y = x - k
            ans = ans.prepend(x + e.lx - 1, y + e.ly - 1)
            x -= 1
        }
    }
    return ans
}

// start at (x,y), go up the diagonal as far as possible,
// and label the result with d
function (e: &EditGraph).look_forward(k: integer, relx: integer) -> integer {
    let rely = relx - k
    let mutable x = relx + e.lx
    let y = rely + e.ly
    if x < e.ux and y < e.uy {
        x += e.seqs.common_prefix_len(x, e.ux, y, e.uy)
    }
    return x
}

function (mutable e: &EditGraph).set_forward(d: integer, k: integer, relx: integer) {
    let x = e.look_forward(k, relx)
    e.vf.set(d, k, x - e.lx)
}

function (mutable e: &EditGraph).get_forward(d: integer, k: integer) -> integer {
    let x = e.vf.get(d, k)
    return x
}

// EditGraph.bdone decides if the backward path has reached the lower left corner
function (mutable e: &EditGraph).bdone(d: integer, k: integer) -> (boolean, Lcs) {
    let x = e.vb.get(d, k)
    let y = x - (k + e.delta)
    if x == 0 and y == 0 {
        return (true, e.backwardlcs(d, k))
    }
    return (false, nil)
}

// run the backward algorithm, until success or up to the limit on D.
// (used only by tests)
function backward(mutable e: &EditGraph) -> Lcs {
    e.set_backward(0, 0, e.ux)
    {
        let (ok, ans) = e.bdone(0, 0)
        if ok {
            return ans
        }
    }
    for d in 0..<e.limit {
        e.set_backward(d + 1, -(d + 1), e.get_backward(d, -d) - 1)
        {
            let (ok, ans) = e.bdone(d + 1, -(d + 1))
            if ok {
                return ans
            }
        }
        e.set_backward(d + 1, d + 1, e.get_backward(d, d))
        {
            let (ok, ans) = e.bdone(d + 1, d + 1)
            if ok {
                return ans
            }
        }
        {
            let mutable k = -d + 1
            while k <= d - 1 {
                let lookv = e.look_backward(k, e.get_backward(d, k - 1))
                let lookh = e.look_backward(k, e.get_backward(d, k + 1) - 1)
                if lookv < lookh {
                    e.set_backward(d + 1, k, lookv)
                } else {
                    e.set_backward(d + 1, k, lookh)
                }
                {
                    let (ok, ans) = e.bdone(d + 1, k)
                    if ok {
                        return ans
                    }
                }
                k += 2
            }
        }
    }
    let mutable kmax = -e.limit - 1
    let mutable diagmin = 1 << 25
    {
        let mutable k = -e.limit
        while k <= e.limit {
            let x = e.get_backward(e.limit, k)
            let y = x - (k + e.delta)
            if x + y < diagmin and x >= 0 and y >= 0 {
                (diagmin, kmax) = (x + y, k)
            }
            k += 2
        }
    }
    if kmax < -e.limit {
        panic(fmt::sprintf("no paths when limit=%d?", e.limit))
    }
    return e.backwardlcs(e.limit, kmax)
}

// recover the lcs by backtracking
function (mutable e: &EditGraph).backwardlcs(mutable d: integer, mutable k: integer) -> Lcs {
    let mutable ans: Lcs = nil
    {
        let mutable x = e.get_backward(d, k)
        while x != e.ux or x - (k + e.delta) != e.uy {
            if ok(d - 1, k - 1) and x == e.get_backward(d - 1, k - 1) {
                (d, k) = (d - 1, k - 1)
                continue
            } else if ok(d - 1, k + 1) and x + 1 == e.get_backward(d - 1, k + 1) {
                (d, k, x) = (d - 1, k + 1, x + 1)
                continue
            }
            let y = x - (k + e.delta)
            ans = ans.append(x + e.lx, y + e.ly)
            x += 1
        }
    }
    return ans
}

// start at (x,y), go down the diagonal as far as possible,
function (e: &EditGraph).look_backward(k: integer, relx: integer) -> integer {
    let rely = relx - (k + e.delta)
    let mutable x = relx + e.lx
    let y = rely + e.ly
    if x > 0 and y > 0 {
        x -= e.seqs.common_suffix_len(0, x, 0, y)
    }
    return x
}

// convert to rectangle, and label the result with d
function (mutable e: &EditGraph).set_backward(d: integer, k: integer, relx: integer) {
    let x = e.look_backward(k, relx)
    e.vb.set(d, k, x - e.lx)
}

function (mutable e: &EditGraph).get_backward(d: integer, k: integer) -> integer {
    let x = e.vb.get(d, k)
    return x
}

function twosided(mutable e: &EditGraph) -> Lcs {
    e.set_forward(0, 0, e.lx)
    e.set_backward(0, 0, e.ux)
    for d in 0..<e.limit {
        {
            let (got, ok) = e.two_done(d, d)
            if ok {
                return e.twolcs(d, d, got)
            }
        }
        e.set_forward(d + 1, -(d + 1), e.get_forward(d, -d))
        e.set_forward(d + 1, d + 1, e.get_forward(d, d) + 1)
        {
            let mutable k = -d + 1
            while k <= d - 1 {
                let lookv = e.look_forward(k, e.get_forward(d, k - 1) + 1)
                let lookh = e.look_forward(k, e.get_forward(d, k + 1))
                if lookv > lookh {
                    e.set_forward(d + 1, k, lookv)
                } else {
                    e.set_forward(d + 1, k, lookh)
                }
                k += 2
            }
        }
        {
            let (got, ok) = e.two_done(d + 1, d)
            if ok {
                return e.twolcs(d + 1, d, got)
            }
        }
        e.set_backward(d + 1, -(d + 1), e.get_backward(d, -d) - 1)
        e.set_backward(d + 1, d + 1, e.get_backward(d, d))
        {
            let mutable k = -d + 1
            while k <= d - 1 {
                let lookv = e.look_backward(k, e.get_backward(d, k - 1))
                let lookh = e.look_backward(k, e.get_backward(d, k + 1) - 1)
                if lookv < lookh {
                    e.set_backward(d + 1, k, lookv)
                } else {
                    e.set_backward(d + 1, k, lookh)
                }
                k += 2
            }
        }
    }
    let mutable kmax = -e.limit - 1
    let mutable diagmax = -1
    {
        let mutable k = -e.limit
        while k <= e.limit {
            let x = e.get_forward(e.limit, k)
            let y = x - k
            if x + y > diagmax and x <= e.ux and y <= e.uy {
                (diagmax, kmax) = (x + y, k)
            }
            k += 2
        }
    }
    if kmax < -e.limit {
        panic(fmt::sprintf("no forward paths when limit=%d?", e.limit))
    }
    let mutable lcs = e.forwardlcs(e.limit, kmax)
    let mutable diagmin = 1 << 25
    {
        let mutable k = -e.limit
        while k <= e.limit {
            let x = e.get_backward(e.limit, k)
            let y = x - (k + e.delta)
            if x + y < diagmin and x >= 0 and y >= 0 {
                (diagmin, kmax) = (x + y, k)
            }
            k += 2
        }
    }
    if kmax < -e.limit {
        panic(fmt::sprintf("no backward paths when limit=%d?", e.limit))
    }
    lcs = lcs.extend(e.backwardlcs(e.limit, kmax))
    let ans = lcs.fix()
    return ans
}

// Does Myers' Lemma apply?
function (mutable e: &EditGraph).two_done(df: integer, db: integer) -> (integer, boolean) {
    if (df + db + e.delta) % 2 != 0 {
        return (0, false)
    }
    let kmin = max(-df, -db + e.delta)
    let kmax = min(df, db + e.delta)
    {
        let mutable k = kmin
        while k <= kmax {
            let x = e.vf.get(df, k)
            let u = e.vb.get(db, k - e.delta)
            if u <= x {
                {
                    let mutable l = k
                    while l <= kmax {
                        let x = e.vf.get(df, l)
                        let y = x - l
                        let u = e.vb.get(db, l - e.delta)
                        let v = u - l
                        if x == u or u == 0 or v == 0 or y == e.uy or x == e.ux {
                            return (l, true)
                        }
                        l += 2
                    }
                }
                return (k, true)
            }
            k += 2
        }
    }
    return (0, false)
}

function (mutable e: &EditGraph).twolcs(df: integer, db: integer, kf: integer) -> Lcs {
    let x = e.vf.get(df, kf)
    let y = x - kf
    let kb = kf - e.delta
    let u = e.vb.get(db, kb)
    let v = u - kf
    if x == u {
        let mutable lcs = e.forwardlcs(df, kf)
        lcs = lcs.extend(e.backwardlcs(db, kb))
        return lcs.sort()
    }
    if u > 0 and ok(df - 1, u - 1 - v) and e.vf.get(df - 1, u - 1 - v) == u - 1 {
        let mutable lcs = e.forwardlcs(df - 1, u - 1 - v)
        lcs = lcs.extend(e.backwardlcs(db, kb))
        return lcs.sort()
    }
    if v > 0 and ok(df - 1, u - (v - 1)) and e.vf.get(df - 1, u - (v - 1)) == u {
        let mutable lcs = e.forwardlcs(df - 1, u - (v - 1))
        lcs = lcs.extend(e.backwardlcs(db, kb))
        return lcs.sort()
    }
    if u == 0 or v == 0 or x == e.ux or y == e.uy {
        if u == 0 or v == 0 {
            return e.backwardlcs(db, kb)
        }
        return e.forwardlcs(df, kf)
    }
    if x + 1 <= e.ux and ok(db - 1, x + 1 - y - e.delta) and e.vb.get(db - 1, x + 1 - y - e.delta) == x + 1 {
        let mutable lcs = e.backwardlcs(db - 1, kb + 1)
        lcs = lcs.extend(e.forwardlcs(df, kf))
        return lcs.sort()
    }
    if y + 1 <= e.uy and ok(db - 1, x - (y + 1) - e.delta) and e.vb.get(db - 1, x - (y + 1) - e.delta) == x {
        let mutable lcs = e.backwardlcs(db - 1, kb - 1)
        lcs = lcs.extend(e.forwardlcs(df, kf))
        return lcs.sort()
    }
    let mutable lcs = e.backwardlcs(db, kb)
    let oldx = e.ux
    let oldy = e.uy
    e.ux = u
    e.uy = v
    lcs = lcs.extend(forward(e))
    (e.ux, e.uy) = (oldx, oldy)
    return lcs.sort()
}
