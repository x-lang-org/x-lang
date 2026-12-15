// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x

import internal.abi

extern function fn0() // defined in assembly

function fn1() {}

let mutable fn_expr: () -> unit

function test() {
	_ = abi::func_pcabi0(fn0)           // line 16, no error
	_ = abi::func_pcabi_internal(fn0)   // line 17, error
	_ = abi::func_pcabi0(fn1)           // line 18, error
	_ = abi::func_pcabi_internal(fn1)   // line 19, no error
	_ = abi::func_pcabi0(fn_expr)       // line 20, error
	_ = abi::func_pcabi_internal(fn_expr) // line 21, no error
}
