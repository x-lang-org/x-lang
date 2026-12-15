// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !netgo && ((cx && unix) || darwin)

// X 0.0.3 — src/net/cx_unix_test.x
module net

import context
import internal.testenv
import testing

export function test_cx_lookup_ip(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let ctx = context::background()
    let (_, err) = cx_lookup_ip(ctx, "ip", "localhost")
    if err != nil {
        t.error(err)
    }
}

export function test_cx_lookup_ip_with_cancel(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, err) = cx_lookup_ip(ctx, "ip", "localhost")
    if err != nil {
        t.error(err)
    }
}

export function test_cx_lookup_port(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let ctx = context::background()
    let (_, err) = cx_lookup_port(ctx, "tcp", "smtp")
    if err != nil {
        t.error(err)
    }
}

export function test_cx_lookup_port_with_cancel(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, err) = cx_lookup_port(ctx, "tcp", "smtp")
    if err != nil {
        t.error(err)
    }
}

export function test_cx_lookup_ptr(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let ctx = context::background()
    let (_, err) = cx_lookup_ptr(ctx, "127.0.0.1")
    if err != nil {
        t.error(err)
    }
}

export function test_cx_lookup_ptr_with_cancel(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, err) = cx_lookup_ptr(ctx, "127.0.0.1")
    if err != nil {
        t.error(err)
    }
}

export function test_cx_lookup_cname(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    defer dns_wait_group.wait()
    {
        let (_, err) = cx_lookup_cname(t.context(), "www.iana.org.")
        if err != nil {
            t.error(err)
        }
    }
}
