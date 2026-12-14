// errorcheck -lang=go1.26
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26416.x
module main

struct T1 {
    t1f1: integer,
    t1f2: integer,
}

struct T2 {
    t2f1: integer,
    t2f2: integer,
    t1: &T1,
}

struct T3 {
    t3f1: integer,
    t2: &T2,
}
