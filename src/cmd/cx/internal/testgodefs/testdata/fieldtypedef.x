// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import "C" as c

export type S1 = C::S1Type

export type S2 = C::S2Type
