// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains declarations to test the assembly in asm1.s.

module testdata

extern function arg1(mutable x: int8, mutable y: uint8)

extern function cpx(mutable x: complex32, mutable y: complex64)
