// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !gccgo

// Translated from go1.27.5 src/internal/abi/funcpc.go
module abi

import unsafe as _

//go:linkname func_pcabi0 internal/abi.FuncPCABI0
// func_pcabi0 returns the entry PC of the function f, which must be a
// direct reference of a function defined as ABI0. Otherwise it is a
// compile-time error.
// Implemented as a compile intrinsic.
export extern function func_pcabi0(f: any) -> uintptr

//go:linkname func_pcabi_internal internal/abi.FuncPCABIInternal
// func_pcabi_internal returns the entry PC of the function f. If f is a
// direct reference of a function, it must be defined as ABIInternal.
// Otherwise it is a compile-time error. If f is not a direct reference
// of a defined function, it assumes that f is a func value. Otherwise
// the behavior is undefined.
// Implemented as a compile intrinsic.
export extern function func_pcabi_internal(f: any) -> uintptr
