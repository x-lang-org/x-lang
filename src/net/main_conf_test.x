// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/main_conf_test.go
module net

import context
import runtime
import testing

function all_resolvers(mutable t: &testing::T, f: (&testing::T) -> unit) {
    t.run("default resolver", f)
    t.run("forced go resolver", function(t: &testing::T) {
        defer force_go_dns()()
        f(t)
    })
    t.run("forced cgo resolver", function(t: &testing::T) {
        defer force_cgo_dns()()
        f(t)
    })
}

// force_go_dns forces the resolver configuration to use the pure Go resolver
// and returns a fixup function to restore the old settings.
function force_go_dns() -> () -> unit {
    let mutable c = system_conf()
    let old_go = c.net_go
    let old_cgo = c.net_cgo
    let fixup = function() {
        c.net_go = old_go
        c.net_cgo = old_cgo
    }
    c.net_go = true
    c.net_cgo = false
    return fixup
}

// force_cgo_dns forces the resolver configuration to use the cgo resolver
// and returns a fixup function to restore the old settings.
function force_cgo_dns() -> () -> unit {
    let mutable c = system_conf()
    let old_go = c.net_go
    let old_cgo = c.net_cgo
    let fixup = function() {
        c.net_go = old_go
        c.net_cgo = old_cgo
    }
    c.net_go = false
    c.net_cgo = true
    return fixup
}

export function test_force_cgo_dns(mutable t: &testing::T) {
    if not CGO_AVAILABLE {
        t.common.skip("cgo resolver not available")
    }
    defer force_cgo_dns()()
    let (mutable order, _) = system_conf().host_lookup_order(nil, "go.dev")
    if order != HOST_LOOKUP_CGO {
        t.common.fatalf("hostLookupOrder returned: %v, want cgo", order)
    }
    (order, _) = system_conf().addr_lookup_order(nil, "192.0.2.1")
    if order != HOST_LOOKUP_CGO {
        t.common.fatalf("addrLookupOrder returned: %v, want cgo", order)
    }
    if system_conf().must_use_go_resolver(nil) {
        t.common.fatal("mustUseGoResolver = true, want false")
    }
}

export function test_force_go_dns(mutable t: &testing::T) {
    let mutable resolver: &Resolver = nil
    if runtime::GOOS == "plan9" {
        resolver = &Resolver { dial: function(_: context::Context, _: string, _: string) -> (Conn, Error) {
            panic("unreachable")
        } }
    }
    defer force_go_dns()()
    let (mutable order, _) = system_conf().host_lookup_order(resolver, "go.dev")
    if order == HOST_LOOKUP_CGO {
        t.common.fatalf("hostLookupOrder returned: %v, want go resolver order", order)
    }
    (order, _) = system_conf().addr_lookup_order(resolver, "192.0.2.1")
    if order == HOST_LOOKUP_CGO {
        t.common.fatalf("addrLookupOrder returned: %v, want go resolver order", order)
    }
    if not system_conf().must_use_go_resolver(resolver) {
        t.common.fatal("mustUseGoResolver = false, want true")
    }
}
