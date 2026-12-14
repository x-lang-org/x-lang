// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/bitvec/bv.go
module bitvec

import math.bits
import cmd.compile.internal.base

const WORD_BITS = 32

const WORD_MASK = WORD_BITS - 1

const WORD_SHIFT = 5

// A BitVec is a bit vector.
export struct BitVec {
    export n: int32,
    export b: [uint32],
}

export function new(n: int32) -> BitVec {
    let nword = (n + WORD_BITS - 1) / WORD_BITS
    return BitVec { n: n, b: ([uint32])::with_length(nword) }
}

export struct Bulk {
    words: [uint32],
    nbit: int32,
    nword: int32,
}

export function new_bulk(nbit: int32, count: int32) -> Bulk {
    let nword = (nbit + WORD_BITS - 1) / WORD_BITS
    let size = (nword as int64) * (count as int64)
    return Bulk { words: ([uint32])::with_length(size), nbit: nbit, nword: nword }
}

export function (mutable b: &Bulk).next() -> BitVec {
    let out = BitVec { n: b.nbit, b: b.words[..<b.nword] }
    b.words = b.words[b.nword..]
    return out
}

export function (bv1: BitVec).eq(bv2: BitVec) -> boolean {
    if bv1.n != bv2.n {
        base::fatalf("bvequal: lengths %d and %d are not equal", bv1.n, bv2.n)
    }
    for (i, x) in bv1.b {
        if x != bv2.b[i] {
            return false
        }
    }
    return true
}

export function (dst: BitVec).copy(src: BitVec) {
    dst.b.copy_from(src.b)
}

export function (bv: BitVec).get(i: int32) -> boolean {
    if i < 0 or i >= bv.n {
        base::fatalf("bvget: index %d is out of bounds with length %d\n", i, bv.n)
    }
    let mask = (1 << ((i % WORD_BITS) as uint)) as uint32
    return bv.b[i >> WORD_SHIFT] & mask != 0
}

export function (mutable bv: BitVec).set(i: int32) {
    if i < 0 or i >= bv.n {
        base::fatalf("bvset: index %d is out of bounds with length %d\n", i, bv.n)
    }
    let mask = (1 << ((i % WORD_BITS) as uint)) as uint32
    bv.b[i / WORD_BITS] |= mask
}

export function (mutable bv: BitVec).unset(i: int32) {
    if i < 0 or i >= bv.n {
        base::fatalf("bvunset: index %d is out of bounds with length %d\n", i, bv.n)
    }
    let mask = (1 << ((i % WORD_BITS) as uint)) as uint32
    bv.b[i / WORD_BITS] &= ~mask
}

// BitVec.next returns the smallest index >= i for which bvget(bv, i) == 1.
// If there is no such index, bvnext returns -1.
export function (bv: BitVec).next(mutable i: int32) -> int32 {
    if i >= bv.n {
        return -1
    }
    if bv.b[i >> WORD_SHIFT] >> ((i & WORD_MASK) as uint) == 0 {
        i &= ~WORD_MASK
        i += WORD_BITS
        while i < bv.n and bv.b[i >> WORD_SHIFT] == 0 {
            i += WORD_BITS
        }
    }
    if i >= bv.n {
        return -1
    }
    let w = bv.b[i >> WORD_SHIFT] >> ((i & WORD_MASK) as uint)
    i += bits::trailing_zeros32(w) as int32
    return i
}

export function (bv: BitVec).is_empty() -> boolean {
    for x in bv.b {
        if x != 0 {
            return false
        }
    }
    return true
}

export function (bv: BitVec).count() -> integer {
    let mutable n = 0
    for x in bv.b {
        n += bits::ones_count32(x)
    }
    return n
}

export function (mutable bv: BitVec).not() {
    for (i, x) in bv.b {
        bv.b[i] = ~x
    }
    if bv.n % WORD_BITS != 0 {
        bv.b[bv.b.length() - 1] &= (1 << ((bv.n % WORD_BITS) as uint)) - 1
    }
}

// union
export function (mutable dst: BitVec).or(src1: BitVec, src2: BitVec) {
    if src1.b.length() == 0 {
        return
    }
    (_, _) = (dst.b[src1.b.length() - 1], src2.b[src1.b.length() - 1])
    for (i, x) in src1.b {
        dst.b[i] = x | src2.b[i]
    }
}

// intersection
export function (mutable dst: BitVec).and(src1: BitVec, src2: BitVec) {
    if src1.b.length() == 0 {
        return
    }
    (_, _) = (dst.b[src1.b.length() - 1], src2.b[src1.b.length() - 1])
    for (i, x) in src1.b {
        dst.b[i] = x & src2.b[i]
    }
}

// difference
export function (mutable dst: BitVec).and_not(src1: BitVec, src2: BitVec) {
    if src1.b.length() == 0 {
        return
    }
    (_, _) = (dst.b[src1.b.length() - 1], src2.b[src1.b.length() - 1])
    for (i, x) in src1.b {
        dst.b[i] = x & ~src2.b[i]
    }
}

export function (bv: BitVec).string() -> string {
    let mutable s = ([byte])::with_length(2 + bv.n)
    s.copy_from("#*")
    {
        let mutable i = 0 as int32
        while i < bv.n {
            let mutable ch = '0' as byte
            if bv.get(i) {
                ch = '1'
            }
            s[2 + i] = ch
            i += 1
        }
    }
    return s as string
}

export function (bv: BitVec).clear() {
    bv.b.clear()
}
