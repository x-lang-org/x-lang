// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !netgo && (dragonfly || freebsd)

// Translated from go1.27.5 src/net/cgo_bsd.go
module net

import "C" as c

const CGO_ADDR_INFO_FLAGS = (c::ai_canonname | c::ai_v4_mapped | c::ai_all) & c::ai_mask
