// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/cgo_darwin.go
module net

import internal.syscall.unix

const CGO_ADDR_INFO_FLAGS = (unix::AI_CANONNAME | unix::AI_V4_MAPPED | unix::AI_ALL) & unix::AI_MASK
