// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4847: initialization cycle is not detected.

// X 0.0.1 — test/fixedbugs/issue4847.x
module p

export type E = integer

export type S = integer

type Matcher = (&S) -> E

function match_list(s: &S) -> E {
    return (match_any_fn as Matcher)(s)
}

let foo = match_list as Matcher

let match_any = match_list as Matcher

function match_any_fn(s: &S) -> E {
    return match_any(s)
}
