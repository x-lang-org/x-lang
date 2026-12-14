// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rand/text_test.go
module rand_test

import crypto.rand
import fmt
import testing

export function test_text(mutable t: &testing::T) {
    let mutable set = ({string: struct {}})::new()
    let mutable index_set: [{character: integer}; 26] = ([{int32: integer}; 26])::zero()
    for i in 0..<index_set.length() {
        index_set[i] = ({character: integer})::new()
    }
    let rounds = 1000
    let mutable done: boolean = false
    for _ in 0..<rounds {
        let s = rand::text()
        if s.length() != 26 {
            t.common.errorf("len(Text()) = %d, want = 26", s.length())
        }
        for (i, r) in s {
            if ('A' > r or r > 'Z') and ('2' > r or r > '7') {
                t.common.errorf("Text()[%d] = %v, outside of base32 alphabet", i, r)
            }
        }
        {
            let (_, ok) = set[s]
            if ok {
                t.common.errorf("Text() = %s, duplicate of previously produced string", s)
            }
        }
        set[s] = struct {}
        done = true
        for (i, r) in s {
            index_set[i][r] += 1
            if index_set[i].length() != 32 {
                done = false
            }
        }
        if done {
            break
        }
    }
    if not done {
        t.common.errorf("failed to produce every char at every index after %d rounds", rounds)
        index_set_table(t, index_set)
    }
}

function index_set_table(mutable t: &testing::T, index_set: [{character: integer}; 26]) {
    let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
    let mutable line = "   "
    for r in alphabet {
        line += fmt::sprintf(" %3s", r as string)
    }
    t.common.log(line)
    for (i, set) in index_set {
        line = fmt::sprintf("%2d:", i)
        for r in alphabet {
            line += fmt::sprintf(" %3d", set[r])
        }
        t.common.log(line)
    }
}
