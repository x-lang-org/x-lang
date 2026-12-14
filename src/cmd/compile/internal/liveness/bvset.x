// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/liveness/bvset.go
module liveness

import cmd.compile.internal.bitvec

const H0 = 2166136261

const HP = 16777619

// BvecSet is a set of bvecs, in initial insertion order.
struct BvecSet {
    index: [integer],
    uniq: [bitvec::BitVec],
}

function (mutable m: &BvecSet).grow() {
    let mutable n = m.index.length() * 2
    if n == 0 {
        n = 32
    }
    let mutable new_index = ([integer])::with_length(n)
    for i in 0..<new_index.length() {
        new_index[i] = -1
    }
    for (i, bv) in m.uniq {
        let mutable h = hashbitmap(H0, bv) % (new_index.length() as uint32)
        loop {
            let j = new_index[h]
            if j < 0 {
                new_index[h] = i
                break
            }
            h += 1
            if h == new_index.length() as uint32 {
                h = 0
            }
        }
    }
    m.index = new_index
}

// BvecSet.add adds bv to the set and returns its index in m.extractUnique,
// and whether it is newly added.
// If it is newly added, the caller must not modify bv after this.
function (mutable m: &BvecSet).add(bv: bitvec::BitVec) -> (integer, boolean) {
    if m.uniq.length() * 4 >= m.index.length() {
        m.grow()
    }
    let mutable index = m.index
    let mutable h = hashbitmap(H0, bv) % (index.length() as uint32)
    loop {
        let j = index[h]
        if j < 0 {
            index[h] = m.uniq.length()
            m.uniq = m.uniq.appending(bv)
            return (m.uniq.length() - 1, true)
        }
        let jlive = m.uniq[j]
        if bv.eq(jlive) {
            return (j, false)
        }
        h += 1
        if h == index.length() as uint32 {
            h = 0
        }
    }
}

// BvecSet.extract_unique returns this slice of unique bit vectors in m, as
// indexed by the result of bvecSet.add.
function (m: &BvecSet).extract_unique() -> [bitvec::BitVec] {
    return m.uniq
}

function hashbitmap(mutable h: uint32, bv: bitvec::BitVec) -> uint32 {
    let n = ((bv.n + 31) / 32) as integer
    {
        let mutable i = 0
        while i < n {
            let w = bv.b[i]
            h = (h * HP) ^ (w & 0xff)
            h = (h * HP) ^ ((w >> 8) & 0xff)
            h = (h * HP) ^ ((w >> 16) & 0xff)
            h = (h * HP) ^ ((w >> 24) & 0xff)
            i += 1
        }
    }
    return h
}
