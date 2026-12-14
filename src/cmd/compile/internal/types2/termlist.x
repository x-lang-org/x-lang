// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/termlist.go
module types2

import strings

// A termlist represents the type set represented by the union
// t1 ∪ y2 ∪ ... tn of the type sets of the terms t1 to tn.
// A termlist is in normal form if all terms are disjoint.
// termlist operations don't require the operands to be in
// normal form.
type Termlist = [&Term_inner]

// all_termlist represents the set of all types.
// It is in normal form.
let all_termlist: Termlist = [&Term_inner {}]

// TERM_SEP is the separator used between individual terms.
const TERM_SEP = " | "

// Termlist.string prints the termlist exactly (without normalization).
export function (xl: Termlist).string() -> string {
    if xl.length() == 0 {
        return "∅"
    }
    let mutable buf = strings::Builder {}
    for (i, x) in xl {
        if i > 0 {
            buf.write_string(TERM_SEP)
        }
        buf.write_string(x.string())
    }
    return buf.string()
}

// Termlist.is_empty reports whether the termlist xl represents the empty set of types.
function (xl: Termlist).is_empty() -> boolean {
    for x in xl {
        if x != nil {
            return false
        }
    }
    return true
}

// Termlist.is_all reports whether the termlist xl represents the set of all types.
function (xl: Termlist).is_all() -> boolean {
    for x in xl {
        if x != nil and x.typ == nil {
            return true
        }
    }
    return false
}

// Termlist.norm returns the normal form of xl.
function (xl: Termlist).norm() -> Termlist {
    let mutable used = ([boolean])::with_length(xl.length())
    let mutable rl: Termlist = nil
    for (i, xi) in xl {
        if xi == nil or used[i] {
            continue
        }
        {
            let mutable j = i + 1
            while j < xl.length() {
                let xj = xl[j]
                if xj == nil or used[j] {
                    j += 1
                    continue
                }
                {
                    let (u1, u2) = xi.union(xj)
                    if u2 == nil {
                        if u1.typ == nil {
                            return all_termlist
                        }
                        xi = u1
                        used[j] = true
                    }
                }
                j += 1
            }
        }
        rl = rl.appending(xi)
    }
    return rl
}

// Termlist.union returns the union xl ∪ yl.
function (xl: Termlist).union(yl: Termlist) -> Termlist {
    return xl.extend(yl).norm()
}

// Termlist.intersect returns the intersection xl ∩ yl.
function (xl: Termlist).intersect(yl: Termlist) -> Termlist {
    if xl.is_empty() or yl.is_empty() {
        return nil
    }
    let mutable rl: Termlist = nil
    for x in xl {
        for y in yl {
            {
                let r = x.intersect(y)
                if r != nil {
                    rl = rl.appending(r)
                }
            }
        }
    }
    return rl.norm()
}

// Termlist.equal reports whether xl and yl represent the same type set.
function (xl: Termlist).equal(yl: Termlist) -> boolean {
    return xl.subset_of(yl) and yl.subset_of(xl)
}

// Termlist.includes reports whether t ∈ xl.
function (xl: Termlist).includes(t: Type) -> boolean {
    for x in xl {
        if x.includes(t) {
            return true
        }
    }
    return false
}

// Termlist.superset_of reports whether y ⊆ xl.
function (xl: Termlist).superset_of(mutable y: &Term_inner) -> boolean {
    for x in xl {
        if y.subset_of(x) {
            return true
        }
    }
    return false
}

// Termlist.subset_of reports whether xl ⊆ yl.
function (xl: Termlist).subset_of(yl: Termlist) -> boolean {
    if yl.is_empty() {
        return xl.is_empty()
    }
    for x in xl {
        if not yl.superset_of(x) {
            return false
        }
    }
    return true
}
