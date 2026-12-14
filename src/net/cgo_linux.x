// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !android && cgo && !netgo

// Translated from go1.27.5 src/net/cgo_linux.go
module net

import "C" as c

// NOTE(rsc): In theory there are approximately balanced
// arguments for and against including AI_ADDRCONFIG
// in the flags (it includes IPv4 results only on IPv4 systems,
// and similarly for IPv6), but in practice setting it causes
// getaddrinfo to return the wrong canonical name on Linux.
// So definitely leave it out.
const CGO_ADDR_INFO_FLAGS = c::ai_canonname | c::ai_v4_mapped | c::ai_all
