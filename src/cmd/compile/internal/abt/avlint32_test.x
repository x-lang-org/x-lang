// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/abt/avlint32_test.go
module abt

import fmt
import strconv
import testing

function make_tree(mutable te: &testing::T, x: [int32], check: boolean) -> (&T, integer, int32, int32) {
    let mutable t: &T = nil
    let mutable k: integer = 0
    let mutable min: int32 = 0
    let mutable max: int32 = 0
    t = &T {}
    k = 0
    min = 0x7fffffff as int32
    max = (-0x80000000) as int32
    let mutable history = []
    for d in x {
        d = d + d
        if check {
            history = history.appending(t.copy())
        }
        t.insert(d, stringer(fmt::sprintf("%v", d)))
        k += 1
        if d < min {
            min = d
        }
        if d > max {
            max = d
        }
        if not check {
            continue
        }
        for (j, old) in history {
            let (s, i) = old.well_formed()
            if s != "" {
                te.common.errorf("Old tree consistency problem %v at k=%d, j=%d, old=\n%v, t=\n%v", s, k, j, old.debug_string(), t.debug_string())
                return (t, k, min, max)
            }
            if i != j {
                te.common.errorf("Wrong tree size %v, expected %v for old %v", i, j, old.debug_string())
            }
        }
        let (s, i) = t.well_formed()
        if s != "" {
            te.common.errorf("Tree consistency problem at %v", s)
            return (t, k, min, max)
        }
        if i != k {
            te.common.errorf("Wrong tree size %v, expected %v for %v", i, k, t.debug_string())
            return (t, k, min, max)
        }
        if t.size() != k {
            te.common.errorf("Wrong t.Size() %v, expected %v for %v", t.size(), k, t.debug_string())
            return (t, k, min, max)
        }
    }
    return (t, k, min, max)
}

function applic_insert(te: &testing::T, x: [int32]) {
    make_tree(te, x, true)
}

function applic_find(mutable te: &testing::T, x: [int32]) {
    let (mutable t, _, _, _) = make_tree(te, x, false)
    for d in x {
        d = d + d
        let s = fmt::sprintf("%v", d)
        let f = t.find(d)
        if s != fmt::sprint(f) {
            te.common.errorf("s(%v) != f(%v)", s, f)
        }
    }
}

function applic_bounds(mutable te: &testing::T, x: [int32]) {
    let (mutable t, _, min, max) = make_tree(te, x, false)
    for d in x {
        d = d + d
        let s = fmt::sprintf("%v", d)
        let (kg, g) = t.glb(d + 1)
        let (kge, ge) = t.glb_eq(d)
        let (kl, l) = t.lub(d - 1)
        let (kle, le) = t.lub_eq(d)
        if d != kg {
            te.common.errorf("d(%v) != kg(%v)", d, kg)
        }
        if d != kl {
            te.common.errorf("d(%v) != kl(%v)", d, kl)
        }
        if d != kge {
            te.common.errorf("d(%v) != kge(%v)", d, kge)
        }
        if d != kle {
            te.common.errorf("d(%v) != kle(%v)", d, kle)
        }
        if s != fmt::sprint(g) {
            te.common.errorf("s(%v) != g(%v)", s, g)
        }
        if s != fmt::sprint(l) {
            te.common.errorf("s(%v) != l(%v)", s, l)
        }
        if s != fmt::sprint(ge) {
            te.common.errorf("s(%v) != ge(%v)", s, ge)
        }
        if s != fmt::sprint(le) {
            te.common.errorf("s(%v) != le(%v)", s, le)
        }
    }
    for d in x {
        d = d + d
        let s = fmt::sprintf("%v", d)
        let (kge, ge) = t.glb_eq(d + 1)
        let (kle, le) = t.lub_eq(d - 1)
        if d != kge {
            te.common.errorf("d(%v) != kge(%v)", d, kge)
        }
        if d != kle {
            te.common.errorf("d(%v) != kle(%v)", d, kle)
        }
        if s != fmt::sprint(ge) {
            te.common.errorf("s(%v) != ge(%v)", s, ge)
        }
        if s != fmt::sprint(le) {
            te.common.errorf("s(%v) != le(%v)", s, le)
        }
    }
    let (kg, g) = t.glb(min)
    let (kge, ge) = t.glb_eq(min - 1)
    let (kl, l) = t.lub(max)
    let (kle, le) = t.lub_eq(max + 1)
    let fmin = t.find(min - 1)
    let fmax = t.find(max + 1)
    if kg != NOT_KEY32 or kge != NOT_KEY32 or kl != NOT_KEY32 or kle != NOT_KEY32 {
        te.common.errorf("Got non-error-key for missing query")
    }
    if g != nil or ge != nil or l != nil or le != nil or fmin != nil or fmax != nil {
        te.common.errorf("Got non-error-data for missing query")
    }
}

function applic_delete_min(mutable te: &testing::T, x: [int32]) {
    let (mutable t, _, _, _) = make_tree(te, x, false)
    let (_, mutable size) = t.well_formed()
    let mutable history = []
    while not t.is_empty() {
        let (k, _) = t.min()
        history = history.appending(t.copy())
        let (kd, _) = t.delete_min()
        if kd != k {
            te.common.errorf("Deleted minimum key %v not equal to minimum %v", kd, k)
        }
        for (j, old) in history {
            let (s, i) = old.well_formed()
            if s != "" {
                te.common.errorf("Tree consistency problem %s at old after DeleteMin, old=\n%stree=\n%v", s, old.debug_string(), t.debug_string())
                return
            }
            if i != x.length() - j {
                te.common.errorf("Wrong old tree size %v, expected %v after DeleteMin, old=\n%vtree\n%v", i, x.length() - j, old.debug_string(), t.debug_string())
                return
            }
        }
        size -= 1
        let (s, i) = t.well_formed()
        if s != "" {
            te.common.errorf("Tree consistency problem at %v after DeleteMin, tree=\n%v", s, t.debug_string())
            return
        }
        if i != size {
            te.common.errorf("Wrong tree size %v, expected %v after DeleteMin", i, size)
            return
        }
        if t.size() != size {
            te.common.errorf("Wrong t.Size() %v, expected %v for %v", t.size(), i, t.debug_string())
            return
        }
    }
}

function applic_delete_max(mutable te: &testing::T, x: [int32]) {
    let (mutable t, _, _, _) = make_tree(te, x, false)
    let (_, mutable size) = t.well_formed()
    let mutable history = []
    while not t.is_empty() {
        let (k, _) = t.max()
        history = history.appending(t.copy())
        let (kd, _) = t.delete_max()
        if kd != k {
            te.common.errorf("Deleted maximum key %v not equal to maximum %v", kd, k)
        }
        for (j, old) in history {
            let (s, i) = old.well_formed()
            if s != "" {
                te.common.errorf("Tree consistency problem %s at old after DeleteMin, old=\n%stree=\n%v", s, old.debug_string(), t.debug_string())
                return
            }
            if i != x.length() - j {
                te.common.errorf("Wrong old tree size %v, expected %v after DeleteMin, old=\n%vtree\n%v", i, x.length() - j, old.debug_string(), t.debug_string())
                return
            }
        }
        size -= 1
        let (s, i) = t.well_formed()
        if s != "" {
            te.common.errorf("Tree consistency problem at %v after DeleteMax, tree=\n%v", s, t.debug_string())
            return
        }
        if i != size {
            te.common.errorf("Wrong tree size %v, expected %v after DeleteMax", i, size)
            return
        }
        if t.size() != size {
            te.common.errorf("Wrong t.Size() %v, expected %v for %v", t.size(), i, t.debug_string())
            return
        }
    }
}

function applic_delete(mutable te: &testing::T, x: [int32]) {
    let (mutable t, _, _, _) = make_tree(te, x, false)
    let (_, mutable size) = t.well_formed()
    let mutable history = []
    let missing = t.delete(11)
    if missing != nil {
        te.common.errorf("Returned a value when there should have been none, %v", missing)
        return
    }
    let (s, i) = t.well_formed()
    if s != "" {
        te.common.errorf("Tree consistency problem at %v after delete of missing value, tree=\n%v", s, t.debug_string())
        return
    }
    if size != i {
        te.common.errorf("Delete of missing data should not change tree size, expected %d, got %d", size, i)
        return
    }
    for d in x {
        d += d
        let v_want = fmt::sprintf("%v", d)
        history = history.appending(t.copy())
        let v = t.delete(d)
        for (j, old) in history {
            let (s, i) = old.well_formed()
            if s != "" {
                te.common.errorf("Tree consistency problem %s at old after DeleteMin, old=\n%stree=\n%v", s, old.debug_string(), t.debug_string())
                return
            }
            if i != x.length() - j {
                te.common.errorf("Wrong old tree size %v, expected %v after DeleteMin, old=\n%vtree\n%v", i, x.length() - j, old.debug_string(), t.debug_string())
                return
            }
        }
        if (assert_as<&Sstring>(v)).s != v_want {
            te.common.errorf("Deleted %v expected %v but got %v", d, v_want, v)
            return
        }
        size -= 1
        let (s, i) = t.well_formed()
        if s != "" {
            te.common.errorf("Tree consistency problem at %v after Delete %d, tree=\n%v", s, d, t.debug_string())
            return
        }
        if i != size {
            te.common.errorf("Wrong tree size %v, expected %v after Delete", i, size)
            return
        }
        if t.size() != size {
            te.common.errorf("Wrong t.Size() %v, expected %v for %v", t.size(), i, t.debug_string())
            return
        }
    }
}

function applic_iterator(mutable te: &testing::T, x: [int32]) {
    let (mutable t, _, _, _) = make_tree(te, x, false)
    let mutable it = t.iterator()
    while not it.done() {
        let (k0, d0) = it.next()
        let (k1, d1) = t.delete_min()
        if k0 != k1 or d0 != d1 {
            te.common.errorf("Iterator and deleteMin mismatch, k0, k1, d0, d1 = %v, %v, %v, %v", k0, k1, d0, d1)
            return
        }
    }
    if t.size() != 0 {
        te.common.errorf("Iterator ended early, remaining tree = \n%s", t.debug_string())
        return
    }
}

function equiv(a: any, b: any) -> boolean {
    let sa = assert_as<&Sstring>(a)
    let sb = assert_as<&Sstring>(b)
    return *sa == *sb
}

function applic_equals(mutable te: &testing::T, x: [int32], y: [int32]) {
    let (mutable t, _, _, _) = make_tree(te, x, false)
    let (mutable u, _, _, _) = make_tree(te, y, false)
    if not t.equiv(t, equiv) {
        te.common.errorf("Equiv failure, t == t, =\n%v", t.debug_string())
        return
    }
    if not t.equiv(t.copy(), equiv) {
        te.common.errorf("Equiv failure, t == t.Copy(), =\n%v", t.debug_string())
        return
    }
    if not t.equiv(u, equiv) {
        te.common.errorf("Equiv failure, t == u, =\n%v", t.debug_string())
        return
    }
    let mutable v = t.copy()
    v.delete_max()
    if t.equiv(v, equiv) {
        te.common.errorf("!Equiv failure, t != v, =\n%v\nand%v\n", t.debug_string(), v.debug_string())
        return
    }
    if v.equiv(u, equiv) {
        te.common.errorf("!Equiv failure, v != u, =\n%v\nand%v\n", v.debug_string(), u.debug_string())
        return
    }
}

function tree(x: [int32]) -> &T {
    let mutable t = &T {}
    for d in x {
        t.insert(d, stringer(fmt::sprintf("%v", d)))
    }
    return t
}

function tree_plus1(x: [int32]) -> &T {
    let mutable t = &T {}
    for d in x {
        t.insert(d, stringer(fmt::sprintf("%v", d + 1)))
    }
    return t
}

export function test_applic_insert(t: &testing::T) {
    applic_insert(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_insert(t, [1, 2, 3, 4])
    applic_insert(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_insert(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_insert(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_insert(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_insert(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_insert(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_applic_find(t: &testing::T) {
    applic_find(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_find(t, [1, 2, 3, 4])
    applic_find(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_find(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_find(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_find(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_find(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_find(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_bounds(t: &testing::T) {
    applic_bounds(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_bounds(t, [1, 2, 3, 4])
    applic_bounds(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_bounds(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_bounds(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_bounds(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_bounds(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_bounds(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_delete_min(t: &testing::T) {
    applic_delete_min(t, [1, 2, 3, 4])
    applic_delete_min(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_delete_min(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_delete_min(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_delete_min(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_delete_min(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_delete_min(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_delete_min(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_delete_max(t: &testing::T) {
    applic_delete_max(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_delete_max(t, [1, 2, 3, 4])
    applic_delete_max(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_delete_max(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_delete_max(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_delete_max(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_delete_max(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_delete_max(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_delete(t: &testing::T) {
    applic_delete(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_delete(t, [1, 2, 3, 4])
    applic_delete(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_delete(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_delete(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_delete(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_delete(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_delete(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_iterator(t: &testing::T) {
    applic_iterator(t, [1, 2, 3, 4])
    applic_iterator(t, [1, 2, 3, 4, 5, 6, 7, 8, 9])
    applic_iterator(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25])
    applic_iterator(t, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_iterator(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_iterator(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_iterator(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24])
    applic_iterator(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

export function test_equals(t: &testing::T) {
    applic_equals(t, [1, 2, 3, 4], [4, 3, 2, 1])
    applic_equals(t, [24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25], [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25])
    applic_equals(t, [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1], [25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    applic_equals(t, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24], [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 24, 22, 20, 18, 16, 14, 12, 10, 8, 6, 4, 2])
}

function first(x: any, y: any) -> any {
    return x
}

function second(x: any, y: any) -> any {
    return y
}

function always_nil(x: any, y: any) -> any {
    return nil
}

function smaller(x: any, y: any) -> any {
    let (xi, _) = strconv::atoi(fmt::sprint(x))
    let (yi, _) = strconv::atoi(fmt::sprint(y))
    if xi < yi {
        return x
    }
    return y
}

function assert(mutable t: &testing::T, mutable expected: &T, mutable got: &T, what: string) {
    let (s, _) = got.well_formed()
    if s != "" {
        t.common.errorf("Tree consistency problem %v for 'got' in assert for %s, tree=\n%v", s, what, got.debug_string())
        return
    }
    if not expected.equiv(got, equiv) {
        t.common.errorf("%s fail, expected\n%vgot\n%v\n", what, expected.debug_string(), got.debug_string())
    }
}

export function test_set_ops(mutable t: &testing::T) {
    let mutable a = tree([1, 2, 3, 4])
    let mutable b = tree([3, 4, 5, 6, 7])
    let aib = tree([3, 4])
    let adb_1 = tree([1, 2])
    let bda_1 = tree([5, 6, 7])
    let aub = tree([1, 2, 3, 4, 5, 6, 7])
    let axb = tree([1, 2, 5, 6, 7])
    let mutable aib1 = a.intersection(b, first)
    assert(t, aib, aib1, "aib1")
    if a.find(3) != aib1.find(3) {
        t.common.errorf("Failed aliasing/reuse check, A/aib1")
    }
    let mutable aib2 = a.intersection(b, second)
    assert(t, aib, aib2, "aib2")
    if b.find(3) != aib2.find(3) {
        t.common.errorf("Failed aliasing/reuse check, B/aib2")
    }
    let mutable aib3 = b.intersection(a, first)
    assert(t, aib, aib3, "aib3")
    if a.find(3) != aib3.find(3) {
        t.common.errorf("Failed aliasing/reuse check, A/aib3")
    }
    let mutable aib4 = b.intersection(a, second)
    assert(t, aib, aib4, "aib4")
    if a.find(3) != aib4.find(3) {
        t.common.errorf("Failed aliasing/reuse check, A/aib4")
    }
    let mutable aub1 = a.union(b, first)
    assert(t, aub, aub1, "aub1")
    if b.find(3) != aub1.find(3) {
        t.common.errorf("Failed aliasing/reuse check, A/aub1")
    }
    let mutable aub2 = a.union(b, second)
    assert(t, aub, aub2, "aub2")
    if b.find(3) != aub2.find(3) {
        t.common.errorf("Failed aliasing/reuse check, B/aub2")
    }
    let mutable aub3 = b.union(a, first)
    assert(t, aub, aub3, "aub3")
    if b.find(3) != aub3.find(3) {
        t.common.errorf("Failed aliasing/reuse check, B/aub3")
    }
    let mutable aub4 = b.union(a, second)
    assert(t, aub, aub4, "aub4")
    if a.find(3) != aub4.find(3) {
        t.common.errorf("Failed aliasing/reuse check, A/aub4")
    }
    let axb1 = a.union(b, always_nil)
    assert(t, axb, axb1, "axb1")
    let axb2 = b.union(a, always_nil)
    assert(t, axb, axb2, "axb2")
    let adb = a.difference(b, always_nil)
    assert(t, adb_1, adb, "adb")
    let bda = b.difference(a, nil)
    assert(t, bda_1, bda, "bda")
    let mutable ap1 = tree_plus1([1, 2, 3, 4])
    let ada1_1 = a.difference(ap1, smaller)
    assert(t, a, ada1_1, "ada1_1")
    let ada1_2 = ap1.difference(a, smaller)
    assert(t, a, ada1_2, "ada1_2")
}

struct Sstring {
    s: string,
}

export function (s: &Sstring).string() -> string {
    return s.s
}

function stringer(s: string) -> any {
    return &Sstring { s: s }
}

// T.well_formed ensures that a red-black tree meets
// all of its invariants and returns a string identifying
// the first problem encountered. If there is no problem
// then the returned string is empty. The size is also
// returned to allow comparison of calculated tree size
// with expected.
function (mutable t: &T).well_formed() -> (string, integer) {
    let mutable s: string = ""
    let mutable i: integer = 0
    if t.root == nil {
        s = ""
        i = 0
        return (s, i)
    }
    return t.root.well_formed_subtree(nil, -0x80000000, 0x7fffffff)
}

// Node32.well_formed_subtree ensures that a red-black subtree meets
// all of its invariants and returns a string identifying
// the first problem encountered. If there is no problem
// then the returned string is empty. The size is also
// returned to allow comparison of calculated tree size
// with expected.
function (mutable t: &Node32).well_formed_subtree(parent: &Node32, key_min: int32, key_max: int32) -> (string, integer) {
    let mutable s: string = ""
    let mutable i: integer = 0
    i = -1
    s = ""
    if key_min >= t.key {
        s = " min >= t.key"
        return (s, i)
    }
    if key_max <= t.key {
        s = " max <= t.key"
        return (s, i)
    }
    let mutable l = t.left
    let mutable r = t.right
    let lh = l.height()
    let rh = r.height()
    let mh = max(lh, rh)
    let th = t.height()
    let mutable dh = lh - rh
    if dh < 0 {
        dh = -dh
    }
    if dh > 1 {
        s = fmt::sprintf(" dh > 1, t=%d", t.key)
        return (s, i)
    }
    if l == nil and r == nil {
        if th != LEAF_HEIGHT {
            s = " leaf height wrong"
            return (s, i)
        }
    }
    if th != mh + 1 {
        s = " th != mh + 1"
        return (s, i)
    }
    if l != nil {
        if th <= lh {
            s = " t.height <= l.height"
        } else if th > 2 + lh {
            s = " t.height > 2+l.height"
        } else if t.key <= l.key {
            s = " t.key <= l.key"
        }
        if s != "" {
            return (s, i)
        }
    }
    if r != nil {
        if th <= rh {
            s = " t.height <= r.height"
        } else if th > 2 + rh {
            s = " t.height > 2+r.height"
        } else if t.key >= r.key {
            s = " t.key >= r.key"
        }
        if s != "" {
            return (s, i)
        }
    }
    let mutable ii = 1
    if l != nil {
        let (res, il) = l.well_formed_subtree(t, key_min, t.key)
        if res != "" {
            s = ".L" + res
            return (s, i)
        }
        ii += il
    }
    if r != nil {
        let (res, ir) = r.well_formed_subtree(t, t.key, key_max)
        if res != "" {
            s = ".R" + res
            return (s, i)
        }
        ii += ir
    }
    i = ii
    return (s, i)
}

export function (mutable t: &T).debug_string() -> string {
    if t.root == nil {
        return ""
    }
    return t.root.debug_string(0)
}

// Node32.debug_string prints the tree with nested information
// to allow an eyeball check on the tree balance.
export function (mutable t: &Node32).debug_string(indent: integer) -> string {
    let mutable s = ""
    if t.left != nil {
        s = s + t.left.debug_string(indent + 1)
    }
    {
        let mutable i = 0
        while i < indent {
            s = s + "    "
            i += 1
        }
    }
    s = s + fmt::sprintf("%v=%v:%d\n", t.key, t.data, t.height_)
    if t.right != nil {
        s = s + t.right.debug_string(indent + 1)
    }
    return s
}
