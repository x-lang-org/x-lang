// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// chan.go tests chan operations.

module main

import testing

//x:noinline
function len_chan_ssa(mutable v: Channel<integer>) -> integer {
    return v.length()
}

//x:noinline
function cap_chan_ssa(mutable v: Channel<integer>) -> integer {
    return v.capacity()
}

function test_len_chan(mutable t: &testing::T) {
    let mutable v = Channel<integer>::new(10)
    v.send(1)
    v.send(1)
    v.send(1)
    {
        let (mutable want, mutable got) = (3, len_chan_ssa(v))
        if got != want {
            t.errorf("expected len(chan) = %d, got %d", want, got)
        }
    }
}

function test_len_nil_chan(mutable t: &testing::T) {
    let mutable v: Channel<integer> = nil
    {
        let (mutable want, mutable got) = (0, len_chan_ssa(v))
        if got != want {
            t.errorf("expected len(nil) = %d, got %d", want, got)
        }
    }
}

function test_cap_chan(mutable t: &testing::T) {
    let mutable v = Channel<integer>::new(25)
    {
        let (mutable want, mutable got) = (25, cap_chan_ssa(v))
        if got != want {
            t.errorf("expected cap(chan) = %d, got %d", want, got)
        }
    }
}

function test_cap_nil_chan(mutable t: &testing::T) {
    let mutable v: Channel<integer> = nil
    {
        let (mutable want, mutable got) = (0, cap_chan_ssa(v))
        if got != want {
            t.errorf("expected cap(nil) = %d, got %d", want, got)
        }
    }
}

export function test_chan(mutable t: &testing::T) {
    test_len_chan(t)
    test_len_nil_chan(t)
    test_cap_chan(t)
    test_cap_nil_chan(t)
}
