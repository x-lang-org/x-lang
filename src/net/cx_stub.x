// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file holds stub versions of the cx functions called on Unix systems.
// We build this file:
// - if using the netgo build tag on a Unix system
// - on a Unix system without the cx resolver functions
//   (Darwin always provides the cx functions, in cx_unix_syscall.go)
// - on wasip1, where cx is never available
//x:build (netgo && unix) || (unix && !cx && !darwin) || js || wasip1

// X 0.0.3 — src/net/cx_stub.x
module net

import context

// CX_AVAILABLE set to false to indicate that the cx resolver
// is not available on this system.
const CX_AVAILABLE = false

function cx_lookup_host(ctx: context::Context, name: string) -> ([string], Error) {
    panic("cx stub: cx not available")
}

function cx_lookup_port(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    panic("cx stub: cx not available")
}

function cx_lookup_ip(ctx: context::Context, network: string, name: string) -> ([IPAddr], Error) {
    panic("cx stub: cx not available")
}

function cx_lookup_cname(ctx: context::Context, name: string) -> (string, Error) {
    panic("cx stub: cx not available")
}

function cx_lookup_ptr(ctx: context::Context, addr: string) -> ([string], Error) {
    panic("cx stub: cx not available")
}
