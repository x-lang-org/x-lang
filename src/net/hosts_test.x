// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/hosts_test.go
module net

import slices
import strings
import testing

struct StaticHostEntry {
    in: string,
    out: [string],
}

let lookup_static_host_tests: [struct { name: string, ents: [StaticHostEntry] }] = [struct { name: string, ents: [StaticHostEntry] } { name: "testdata/hosts", ents: [
    StaticHostEntry { in: "odin", out: ["127.0.0.2", "127.0.0.3", "::2"] },
    StaticHostEntry { in: "thor", out: ["127.1.1.1"] },
    StaticHostEntry { in: "ullr", out: ["127.1.1.2"] },
    StaticHostEntry { in: "ullrhost", out: ["127.1.1.2"] },
    StaticHostEntry { in: "localhost", out: ["fe80::1%lo0"] }
] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/singleline-hosts", ents: [StaticHostEntry { in: "odin", out: ["127.0.0.2"] }] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/ipv4-hosts", ents: [StaticHostEntry { in: "localhost", out: ["127.0.0.1", "127.0.0.2", "127.0.0.3"] }, StaticHostEntry { in: "localhost.localdomain", out: ["127.0.0.3"] }] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/ipv6-hosts", ents: [StaticHostEntry { in: "localhost", out: ["::1", "fe80::1", "fe80::2%lo0", "fe80::3%lo0"] }, StaticHostEntry { in: "localhost.localdomain", out: ["fe80::3%lo0"] }] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/case-hosts", ents: [StaticHostEntry { in: "PreserveMe", out: ["127.0.0.1", "::1"] }, StaticHostEntry { in: "PreserveMe.local", out: ["127.0.0.1", "::1"] }] }]

export function test_lookup_static_host(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    for tt in lookup_static_host_tests {
        hosts_file_path = tt.name
        for ent in tt.ents {
            test_static_host(t, tt.name, ent)
        }
    }
}

function test_static_host(mutable t: &testing::T, hosts_path: string, ent: StaticHostEntry) {
    let ins = [ent.in, abs_domain_name(ent.in), strings::to_lower(ent.in), strings::to_upper(ent.in)]
    for in in ins {
        let (addrs, _) = lookup_static_host(in)
        if not slices::equal(addrs, ent.out) {
            t.common.errorf("%s, lookupStaticHost(%s) = %v; want %v", hosts_path, in, addrs, ent.out)
        }
    }
}

let lookup_static_addr_tests: [struct { name: string, ents: [StaticHostEntry] }] = [struct { name: string, ents: [StaticHostEntry] } { name: "testdata/hosts", ents: [
    StaticHostEntry { in: "255.255.255.255", out: ["broadcasthost"] },
    StaticHostEntry { in: "127.0.0.2", out: ["odin"] },
    StaticHostEntry { in: "127.0.0.3", out: ["odin"] },
    StaticHostEntry { in: "::2", out: ["odin"] },
    StaticHostEntry { in: "127.1.1.1", out: ["thor"] },
    StaticHostEntry { in: "127.1.1.2", out: ["ullr", "ullrhost"] },
    StaticHostEntry { in: "fe80::1%lo0", out: ["localhost"] }
] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/singleline-hosts", ents: [StaticHostEntry { in: "127.0.0.2", out: ["odin"] }] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/ipv4-hosts", ents: [StaticHostEntry { in: "127.0.0.1", out: ["localhost"] }, StaticHostEntry { in: "127.0.0.2", out: ["localhost"] }, StaticHostEntry { in: "127.0.0.3", out: ["localhost", "localhost.localdomain"] }] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/ipv6-hosts", ents: [StaticHostEntry { in: "::1", out: ["localhost"] }, StaticHostEntry { in: "fe80::1", out: ["localhost"] }, StaticHostEntry { in: "fe80::2%lo0", out: ["localhost"] }, StaticHostEntry { in: "fe80::3%lo0", out: ["localhost", "localhost.localdomain"] }] }, struct { name: string, ents: [StaticHostEntry] } { name: "testdata/case-hosts", ents: [StaticHostEntry { in: "127.0.0.1", out: ["PreserveMe", "PreserveMe.local"] }, StaticHostEntry { in: "::1", out: ["PreserveMe", "PreserveMe.local"] }] }]

export function test_lookup_static_addr(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    for tt in lookup_static_addr_tests {
        hosts_file_path = tt.name
        for ent in tt.ents {
            test_static_addr(t, tt.name, ent)
        }
    }
}

function test_static_addr(mutable t: &testing::T, hosts_path: string, mutable ent: StaticHostEntry) {
    let hosts = lookup_static_addr(ent.in)
    for i in 0..<ent.out.length() {
        ent.out[i] = abs_domain_name(ent.out[i])
    }
    if not slices::equal(hosts, ent.out) {
        t.common.errorf("%s, lookupStaticAddr(%s) = %v; want %v", hosts_path, ent.in, hosts, ent.out)
    }
}

export function test_host_cache_modification(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/ipv4-hosts"
    let mutable ent = StaticHostEntry { in: "localhost", out: ["127.0.0.1", "127.0.0.2", "127.0.0.3"] }
    test_static_host(t, hosts_file_path, ent)
    let (mutable addrs, _) = lookup_static_host(ent.in)
    for i in 0..<addrs.length() {
        addrs[i] += "junk"
    }
    test_static_host(t, hosts_file_path, ent)
    hosts_file_path = "testdata/ipv6-hosts"
    ent = StaticHostEntry { in: "::1", out: ["localhost"] }
    test_static_addr(t, hosts_file_path, ent)
    let mutable hosts = lookup_static_addr(ent.in)
    for i in 0..<hosts.length() {
        hosts[i] += "junk"
    }
    test_static_addr(t, hosts_file_path, ent)
}

let lookup_static_host_aliases_test: [struct { lookup: string, res: string }] = [
    struct { lookup: string, res: string } { lookup: "test", res: "test" },
    struct { lookup: string, res: string } { lookup: "test2.example.com", res: "test2.example.com" },
    struct { lookup: string, res: string } { lookup: "2.test", res: "test2.example.com" },
    struct { lookup: string, res: string } { lookup: "test3.example.com", res: "3.test" },
    struct { lookup: string, res: string } { lookup: "3.test", res: "3.test" },
    struct { lookup: string, res: string } { lookup: "example.com", res: "example.com" },
    struct { lookup: string, res: string } { lookup: "test5.example.com", res: "test4.example.com" },
    struct { lookup: string, res: string } { lookup: "5.test", res: "test4.example.com" },
    struct { lookup: string, res: string } { lookup: "4.test", res: "test4.example.com" },
    struct { lookup: string, res: string } { lookup: "test4.example.com", res: "test4.example.com" }
]

export function test_lookup_static_host_aliases(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/aliases"
    for ent in lookup_static_host_aliases_test {
        test_lookup_static_host_aliases_inner(t, ent.lookup, abs_domain_name(ent.res))
    }
}

function test_lookup_static_host_aliases_inner(mutable t: &testing::T, lookup: string, lookup_res: string) {
    let ins = [lookup, abs_domain_name(lookup), strings::to_lower(lookup), strings::to_upper(lookup)]
    for in in ins {
        let (_, res) = lookup_static_host(in)
        if res != lookup_res {
            t.common.errorf("lookupStaticHost(%v): got %v, want %v", in, res, lookup_res)
        }
    }
}
