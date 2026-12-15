// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo && !netgo

// X 0.0.2 — src/net/cgo_openbsd.x
module net

import "C" as c

const CGO_ADDR_INFO_FLAGS = c::ai_canonname
