// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx && !netgo

// X 0.0.3 — src/net/cx_openbsd.x
module net

import "C" as c

const CX_ADDR_INFO_FLAGS = c::ai_canonname
