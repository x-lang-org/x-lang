// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package cx contains runtime support for code generated
// by the cx tool.  See the documentation for the cx command
// for details on using cx.
// 

// X 0.0.3 — src/runtime/cx/cx.x
module cx

import "C" as c
import internal.runtime.sys

// Incomplete is used specifically for the semantics of incomplete C types.
export struct Incomplete {
    _: sys::NotInHeap,
}
