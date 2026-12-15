// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx && !netgo && (dragonfly || freebsd)

// X 0.0.3 — src/net/cx_bsd.x
module net

import "C" as c

const CX_ADDR_INFO_FLAGS = (c::ai_canonname | c::ai_v4_mapped | c::ai_all) & c::ai_mask
