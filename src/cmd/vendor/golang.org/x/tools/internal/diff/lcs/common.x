// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/lcs/common.go
module lcs

import log
import sort

// Lcs is a longest common sequence
type Lcs = [Diag]

// A diag is a piece of the edit graph where A[X+i] == B[Y+i], for 0<=i<Len.
// All computed diagonals are parts of a longest common subsequence.
struct Diag {
    export x: integer,
    export y: integer,
    export len: integer,
}

// Lcs.sort sorts in place, by lowest X, and if tied, inversely by Len
function (l: Lcs).sort() -> Lcs {
    sort::slice(l, function(i: integer, j: integer) -> boolean {
        if l[i].x != l[j].x {
            return l[i].x < l[j].x
        }
        return l[i].len > l[j].len
    })
    return l
}

// validate that the elements of the lcs do not overlap
// (can only happen when the two-sided algorithm ends early)
// expects the lcs to be sorted
function (l: Lcs).valid() -> boolean {
    {
        let mutable i = 1
        while i < l.length() {
            if l[i - 1].x + l[i - 1].len > l[i].x {
                return false
            }
            if l[i - 1].y + l[i - 1].len > l[i].y {
                return false
            }
            i += 1
        }
    }
    return true
}

// repair overlapping lcs
// only called if two-sided stops early
function (l: Lcs).fix() -> Lcs {
    if l.length() == 0 {
        return nil
    }
    sort::slice(l, function(i: integer, j: integer) -> boolean {
        return l[i].len > l[j].len
    })
    let mutable tmp = Lcs::with_capacity(l.length())
    tmp = tmp.appending(l[0])
    {
        let mutable i = 1
        while i < l.length() {
            let mutable dir: Direction = 0
            let mutable nxt = l[i]
            for in in tmp {
                {
                    (dir, nxt) = overlap(in, nxt)
                    if dir == EMPTY or dir == BAD {
                        break
                    }
                }
            }
            if nxt.len > 0 and dir != BAD {
                tmp = tmp.appending(nxt)
            }
            i += 1
        }
    }
    tmp.sort()
    if false and not tmp.valid() {
        log::fatalf("here %d", tmp.length())
    }
    return tmp
}

type Direction = integer

const EMPTY: Direction = 0

const LEFTDOWN: Direction = 1

const RIGHTUP: Direction = 2

const BAD: Direction = 3

// overlap trims the proposed diag prop  so it doesn't overlap with
// the existing diag that has already been added to the lcs.
function overlap(exist: Diag, mutable prop: Diag) -> (Direction, Diag) {
    if prop.x <= exist.x and exist.x < prop.x + prop.len {
        let delta = prop.x + prop.len - exist.x
        prop.len -= delta
        if prop.len <= 0 {
            return (EMPTY, prop)
        }
    }
    if exist.x <= prop.x and prop.x < exist.x + exist.len {
        let delta = exist.x + exist.len - prop.x
        prop.len -= delta
        if prop.len <= 0 {
            return (EMPTY, prop)
        }
        prop.x += delta
        prop.y += delta
    }
    if prop.y <= exist.y and exist.y < prop.y + prop.len {
        let delta = prop.y + prop.len - exist.y
        prop.len -= delta
        if prop.len <= 0 {
            return (EMPTY, prop)
        }
    }
    if exist.y <= prop.y and prop.y < exist.y + exist.len {
        let delta = exist.y + exist.len - prop.y
        prop.len -= delta
        if prop.len <= 0 {
            return (EMPTY, prop)
        }
        prop.x += delta
        prop.y += delta
    }
    if prop.x + prop.len <= exist.x and prop.y + prop.len <= exist.y {
        return (LEFTDOWN, prop)
    }
    if exist.x + exist.len <= prop.x and exist.y + exist.len <= prop.y {
        return (RIGHTUP, prop)
    }
    return (BAD, prop)
}

// Lcs.prepend a diagonal (x,y)-(x+1,y+1) segment either to an empty lcs
// or to its first Diag. prepend is only called to extend diagonals
// the backward direction.
function (mutable lcs: Lcs).prepend(x: integer, y: integer) -> Lcs {
    if lcs.length() > 0 {
        let mutable d = &lcs[0]
        if d.x as integer == x + 1 and d.y as integer == y + 1 {
            (d.x, d.y) = (x as integer, y as integer)
            d.len += 1
            return lcs
        }
    }
    let r = Diag { x: x as integer, y: y as integer, len: 1 }
    lcs = [r].extend(lcs)
    return lcs
}

// Lcs.append appends a diagonal, or extends the existing one.
// by adding the edge (x,y)-(x+1.y+1). append is only called
// to extend diagonals in the forward direction.
function (mutable lcs: Lcs).append(x: integer, y: integer) -> Lcs {
    if lcs.length() > 0 {
        let mutable last = &lcs[lcs.length() - 1]
        if last.x + last.len == x and last.y + last.len == y {
            last.len += 1
            return lcs
        }
    }
    return lcs.appending(Diag { x: x, y: y, len: 1 })
}

// enforce constraint on d, k
function ok(d: integer, k: integer) -> boolean {
    return d >= 0 and -d <= k and k <= d
}
