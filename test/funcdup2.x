// errorcheck

// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

export let mutable t: interface { function f1(i: integer) -> integer; function f2(i: integer, i: integer); function f3() -> (integer, integer) }

export let mutable t1_1: (i: integer, i: integer) -> unit

export let mutable t2: (i: integer) -> integer

export let mutable t3: () -> (integer, integer)
