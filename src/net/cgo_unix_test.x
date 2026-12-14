// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !netgo && ((cgo && unix) || darwin)

// Translated from go1.27.5 src/net/cgo_unix_test.go
module net

import context
import internal.testenv
import testing

export function test_cgo_lookup_ip(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let ctx = context::background()
    let (_, err) = cgo_lookup_ip(ctx, "ip", "localhost")
    if err != nil {
        t.common.error(err)
    }
}

export function test_cgo_lookup_ip_with_cancel(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, err) = cgo_lookup_ip(ctx, "ip", "localhost")
    if err != nil {
        t.common.error(err)
    }
}

export function test_cgo_lookup_port(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let ctx = context::background()
    let (_, err) = cgo_lookup_port(ctx, "tcp", "smtp")
    if err != nil {
        t.common.error(err)
    }
}

export function test_cgo_lookup_port_with_cancel(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, err) = cgo_lookup_port(ctx, "tcp", "smtp")
    if err != nil {
        t.common.error(err)
    }
}

export function test_cgo_lookup_ptr(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let ctx = context::background()
    let (_, err) = cgo_lookup_ptr(ctx, "127.0.0.1")
    if err != nil {
        t.common.error(err)
    }
}

export function test_cgo_lookup_ptr_with_cancel(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, err) = cgo_lookup_ptr(ctx, "127.0.0.1")
    if err != nil {
        t.common.error(err)
    }
}

export function test_cgo_lookup_cname(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    defer dns_wait_group.wait()
    {
        let (_, err) = cgo_lookup_cname(t.common.context(), "www.iana.org.")
        if err != nil {
            t.common.error(err)
        }
    }
}
