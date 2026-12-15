// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the useless-assignment checker.

module assign

import math.rand

export struct ST {
    x: integer,
    l: [integer],
}

export function (mutable s: &ST).setx(mutable x: integer, mutable ch: Channel<integer>) {
    x = x
    s.x = s.x
    s.l[0] = s.l[0]
    s.l[num()] = s.l[num()]
    let mutable rng = rand::new(rand::new_source(0))
    s.l[rng.intn(s.l.length())] = s.l[rng.intn(s.l.length())]
    s.l[ch.receive()] = s.l[ch.receive()]
}

function num() -> integer {
    return 2
}
