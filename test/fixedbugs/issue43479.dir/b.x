// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43479.dir/b.x
module b

import "./a" as a_pkg

export let here = a_pkg::new()

export let dir = here.dir

export alias T = struct { export here: a_pkg::Here, export i: a_pkg::I }

export let mutable x: T

// Test exporting the type of method values for anonymous structs with
// promoted methods.
export let a = a_pkg::a

export let b = a_pkg::b

export let c = a_pkg::c

export let d = a_pkg::d

export let e = a_pkg::e

export let f = a_pkg::f

export let g = (*a_pkg::t).dir

export let h = a_pkg::t.dir

export let i = a_pkg::x.dir

export let j = (*a_pkg::t).m

export let k = a_pkg::t.m

export let l = a_pkg::x.m

export let m = (*t).dir

export let n = t.dir

export let o = x.dir

export let p = (*t).m

export let q = t.m

export let r = x.m
