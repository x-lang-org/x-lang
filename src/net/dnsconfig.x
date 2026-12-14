// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/dnsconfig.go
module net

import os
import sync.atomic
import time
import unsafe as _

// default_ns is the default name servers to use in the absence of DNS configuration.
// defaultNS should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/pojntfx/hydrapp/hydrapp
// - github.com/mtibben/androiddnsfix
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname default_ns net.defaultNS
let mutable default_ns = ["127.0.0.1:53", "[::1]:53"]

// DnsConfig.is_default_ns reports whether the c.servers field is set to `default_ns`, meaning that
// no nameservers were specified in /etc/resolv.conf, thus the default ones are used.
function (mutable c: &DnsConfig).is_default_ns() -> boolean {
    return c.servers.length() == default_ns.length() and &c.servers[0] == &default_ns[0]
}

//go:linkname get_hostname net.getHostname
let get_hostname = os::hostname

struct DnsConfig {
    servers: [string],
    search: [string],
    ndots: integer,
    timeout: time::Duration,
    attempts: integer,
    rotate: boolean,
    unknown_opt: boolean,
    lookup: [string],
    err: Error,
    mtime: time::Time,
    soffset: uint32,
    single_request: boolean,
    use_tcp: boolean,
    trust_ad: boolean,
    no_reload: boolean,
}

// DnsConfig.server_offset returns an offset that can be used to determine
// indices of servers in c.servers when making queries.
// When the rotate option is enabled, this offset increases.
// Otherwise it is always 0.
function (mutable c: &DnsConfig).server_offset() -> uint32 {
    if c.rotate {
        return atomic::add_uint32(&c.soffset, 1) - 1
    }
    return 0
}
