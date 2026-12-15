// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// map.go tests map operations.

module main

import testing

//x:noinline
function len_map_ssa(mutable v: {integer: integer}) -> integer {
    return v.length()
}

function test_len_map(mutable t: &testing::T) {
    let mutable v = ({integer: integer})::new()
    v[0] = 0
    v[1] = 0
    v[2] = 0
    {
        let (mutable want, mutable got) = (3, len_map_ssa(v))
        if got != want {
            t.errorf("expected len(map) = %d, got %d", want, got)
        }
    }
}

function test_len_nil_map(mutable t: &testing::T) {
    let mutable v: {integer: integer} = nil
    {
        let (mutable want, mutable got) = (0, len_map_ssa(v))
        if got != want {
            t.errorf("expected len(nil) = %d, got %d", want, got)
        }
    }
}

export function test_map(mutable t: &testing::T) {
    test_len_map(t)
    test_len_nil_map(t)
}
