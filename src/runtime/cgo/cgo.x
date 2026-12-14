// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package cgo contains runtime support for code generated
// by the cgo tool.  See the documentation for the cgo command
// for details on using cgo.
// 

// Translated from go1.27.5 src/runtime/cgo/cgo.go
module cgo

import "C" as c
import internal.runtime.sys

// Incomplete is used specifically for the semantics of incomplete C types.
export struct Incomplete {
    _not_in_heap: sys::NotInHeap,
}
