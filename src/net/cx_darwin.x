// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/cx_darwin.x
module net

import internal.syscall.unix

const CX_ADDR_INFO_FLAGS = (unix::AI_CANONNAME | unix::AI_V4_MAPPED | unix::AI_ALL) & unix::AI_MASK
