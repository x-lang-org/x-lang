// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file holds stub versions of the cgo functions called on Unix systems.
// We build this file:
// - if using the netgo build tag on a Unix system
// - on a Unix system without the cgo resolver functions
//   (Darwin always provides the cgo functions, in cgo_unix_syscall.go)
// - on wasip1, where cgo is never available
//go:build (netgo && unix) || (unix && !cgo && !darwin) || js || wasip1

// Translated from go1.27.5 src/net/cgo_stub.go
module net

import context

// CGO_AVAILABLE set to false to indicate that the cgo resolver
// is not available on this system.
const CGO_AVAILABLE = false

function cgo_lookup_host(ctx: context::Context, name: string) -> ([string], Error) {
    panic("cgo stub: cgo not available")
}

function cgo_lookup_port(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    panic("cgo stub: cgo not available")
}

function cgo_lookup_ip(ctx: context::Context, network: string, name: string) -> ([IPAddr], Error) {
    panic("cgo stub: cgo not available")
}

function cgo_lookup_cname(ctx: context::Context, name: string) -> (string, Error) {
    panic("cgo stub: cgo not available")
}

function cgo_lookup_ptr(ctx: context::Context, addr: string) -> ([string], Error) {
    panic("cgo stub: cgo not available")
}
