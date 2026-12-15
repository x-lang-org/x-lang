// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import "C" as c

export type TT = C::Struct_tt

export type S = C::Struct_s
