// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/hook.go
module net

import context

// if non-nil, overrides dialTCP.
let mutable test_hook_dial_tcp: (context::Context, string, &TCPAddr, &TCPAddr) -> (&TCPConn, Error) = nil

let test_hook_lookup_ip = function(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
    return fn(ctx, network, host)
}

let test_pre_hook_set_keep_alive = function(_: &NetFD) {
}

let test_hook_set_keep_alive = function(_: KeepAliveConfig) {
}

// test_hook_step_time sleeps until time has moved forward by a nonzero amount.
// This helps to avoid flakes in timeout tests by ensuring that an implausibly
// short deadline (such as 1ns in the future) is always expired by the time
// a relevant system call occurs.
let test_hook_step_time = function() {
}
