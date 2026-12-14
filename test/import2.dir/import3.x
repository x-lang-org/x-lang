// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that all the types from import2.go made it
// intact and with the same meaning, by assigning to or using them.

// X 0.0.1 — test/import2.dir/import3.x
module main

extern function f3(_: () -> () -> integer)

function main() {
    p.f3(p.f1)
    p.f3(p.f2())
    f3(p.f1)
    f3(p.f2())
    p.c1 = nil as Channel<Channel<integer>>
    p.c2 = nil as Channel<Channel<integer>>
    p.c3 = nil as Channel<Channel<integer>>
    p.c4 = nil as Channel<Channel<integer>>
    p.c5 = nil as Channel<Channel<integer>>
    p.c6 = nil as Channel<Channel<integer>>
    p.c7 = nil as Channel<Channel<integer>>
    p.c8 = nil as Channel<Channel<Channel<integer>>>
    p.c9 = nil as Channel<Channel<Channel<integer>>>
    p.c10 = nil as Channel<Channel<Channel<integer>>>
    p.c11 = nil as Channel<Channel<Channel<integer>>>
    p.c12 = nil as Channel<Channel<Channel<integer>>>
    p.c13 = nil as Channel<Channel<Channel<integer>>>
    p.r1 = nil as Channel<Channel<integer>>
    p.r3 = nil as Channel<Channel<integer>>
    p.r4 = nil as Channel<Channel<integer>>
    p.r5 = nil as Channel<Channel<integer>>
    p.r6 = nil as Channel<Channel<integer>>
    p.r7 = nil as Channel<Channel<integer>>
    p.r8 = nil as Channel<Channel<Channel<integer>>>
    p.r9 = nil as Channel<Channel<Channel<integer>>>
    p.r10 = nil as Channel<Channel<Channel<integer>>>
    p.r11 = nil as Channel<Channel<Channel<integer>>>
    p.r12 = nil as Channel<Channel<Channel<integer>>>
    p.r13 = nil as Channel<Channel<Channel<integer>>>
}
