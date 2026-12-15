// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/types2/trie_test.x
module types2

import fmt
import testing

export function test_trie(mutable t: &testing::T) {
    let strie = Trie<string>::new()
    let okay = function(index: [integer]...) {
        let s = fmt::sprintf("%x", index)
        {
            let (p, n) = strie.insert_inner(index, s)
            if n != 0 {
                t.errorf("%s collided with %s (n = %d)", s, p, n)
            }
        }
    }
    let fail = function(collision: string, index: [integer]...) {
        let s = fmt::sprintf("%x", index)
        {
            let (p, n) = strie.insert_inner(index, s)
            if n == 0 {
                t.errorf("%s did not collide", s)
            } else if p != collision {
                t.errorf("%s collided with %s (n == %d), want %s", s, p, n, collision)
            }
        }
    }
    strie.clear()
    okay(0)
    fail("[0]", 0)
    strie.clear()
    okay(0)
    fail("[0]", 0, 1, 2, 3, 4, 5)
    strie.clear()
    okay(1, 2)
    okay(1, 3)
    okay(1, 4, 5)
    okay(1, 4, 2)
    fail("[1 4 2]", 1, 4)
    fail("[1 4 5]", 1, 4, 5)
    okay(1, 4, 3)
    okay(2, 1)
    okay(2, 2)
    fail("[2 2]", 2, 2, 3)
    strie.clear()
    okay(0, 1, 2, 3, 4, 5)
    okay(0, 1, 2, 3, 4, 6)
    okay(0, 1, 2, 3, 4, 7)
    okay(0, 1, 2, 3, 4, 8, 1)
    okay(0, 1, 2, 3, 4, 4)
    fail("[0 1 2 3 4 4]", 0, 1, 2, 3)
}

export function test_any_value(mutable t: &testing::T) {
    let atrie = Trie<any>::new()
    let val = function(v: integer) -> &integer {
        return &v
    }(42)
    let (mutable alt, mutable n) = atrie.insert_inner([0], val)
    if n != 0 {
        t.errorf("unexpected collision (n = %d)", n)
    }
    if alt != val {
        t.errorf("unexpected result (alt = %#x, val = %#x)", alt, val)
    }
    (alt, n) = atrie.insert_inner([0], val)
    if n == 0 {
        t.errorf("expected collision")
    }
    if alt != val {
        t.errorf("unexpected result (alt = %#x, val = %#x)", alt, val)
    }
}
