// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/dnsconfig_unix_test.go
module net

import errors
import io.fs
import os
import reflect
import slices
import strings
import testing
import time

let dns_read_config_tests: [struct { name: string, want: &DnsConfig }] = [struct { name: string, want: &DnsConfig } { name: "testdata/resolv.conf", want: &DnsConfig {
    servers: ["8.8.8.8:53", "[2001:4860:4860::8888]:53", "[fe80::1%lo0]:53"],
    search: ["localdomain."],
    ndots: 5,
    timeout: 10 * time::SECOND,
    attempts: 3,
    rotate: true,
    unknown_opt: true,
} }, struct { name: string, want: &DnsConfig } { name: "testdata/domain-resolv.conf", want: &DnsConfig { servers: ["8.8.8.8:53"], search: ["localdomain."], ndots: 1, timeout: 5 * time::SECOND, attempts: 2 } }, struct { name: string, want: &DnsConfig } { name: "testdata/search-resolv.conf", want: &DnsConfig { servers: ["8.8.8.8:53"], search: ["test.", "invalid."], ndots: 1, timeout: 5 * time::SECOND, attempts: 2 } }, struct { name: string, want: &DnsConfig } { name: "testdata/search-single-dot-resolv.conf", want: &DnsConfig { servers: ["8.8.8.8:53"], search: [], ndots: 1, timeout: 5 * time::SECOND, attempts: 2 } }, struct { name: string, want: &DnsConfig } { name: "testdata/empty-resolv.conf", want: &DnsConfig { servers: default_ns, ndots: 1, timeout: 5 * time::SECOND, attempts: 2, search: ["domain.local."] } }, struct { name: string, want: &DnsConfig } { name: "testdata/invalid-ndots-resolv.conf", want: &DnsConfig { servers: default_ns, ndots: 0, timeout: 5 * time::SECOND, attempts: 2, search: ["domain.local."] } }, struct { name: string, want: &DnsConfig } { name: "testdata/large-ndots-resolv.conf", want: &DnsConfig { servers: default_ns, ndots: 15, timeout: 5 * time::SECOND, attempts: 2, search: ["domain.local."] } }, struct { name: string, want: &DnsConfig } { name: "testdata/negative-ndots-resolv.conf", want: &DnsConfig { servers: default_ns, ndots: 0, timeout: 5 * time::SECOND, attempts: 2, search: ["domain.local."] } }, struct { name: string, want: &DnsConfig } { name: "testdata/openbsd-resolv.conf", want: &DnsConfig {
    ndots: 1,
    timeout: 5 * time::SECOND,
    attempts: 2,
    lookup: ["file", "bind"],
    servers: ["169.254.169.254:53", "10.240.0.1:53"],
    search: ["c.symbolic-datum-552.internal."],
} }, struct { name: string, want: &DnsConfig } { name: "testdata/single-request-resolv.conf", want: &DnsConfig {
    servers: default_ns,
    ndots: 1,
    single_request: true,
    timeout: 5 * time::SECOND,
    attempts: 2,
    search: ["domain.local."],
} }, struct { name: string, want: &DnsConfig } { name: "testdata/single-request-reopen-resolv.conf", want: &DnsConfig {
    servers: default_ns,
    ndots: 1,
    single_request: true,
    timeout: 5 * time::SECOND,
    attempts: 2,
    search: ["domain.local."],
} }, struct { name: string, want: &DnsConfig } { name: "testdata/linux-use-vc-resolv.conf", want: &DnsConfig {
    servers: default_ns,
    ndots: 1,
    use_tcp: true,
    timeout: 5 * time::SECOND,
    attempts: 2,
    search: ["domain.local."],
} }, struct { name: string, want: &DnsConfig } { name: "testdata/freebsd-usevc-resolv.conf", want: &DnsConfig {
    servers: default_ns,
    ndots: 1,
    use_tcp: true,
    timeout: 5 * time::SECOND,
    attempts: 2,
    search: ["domain.local."],
} }, struct { name: string, want: &DnsConfig } { name: "testdata/openbsd-tcp-resolv.conf", want: &DnsConfig {
    servers: default_ns,
    ndots: 1,
    use_tcp: true,
    timeout: 5 * time::SECOND,
    attempts: 2,
    search: ["domain.local."],
} }]

export function test_dns_read_config(mutable t: &testing::T) {
    let orig_get_hostname = get_hostname
    defer function() {
        get_hostname = orig_get_hostname
    }()
    get_hostname = function() -> (string, Error) {
        return ("host.domain.local", nil)
    }
    for tt in dns_read_config_tests {
        let mutable want = *tt.want
        if want.search.length() == 0 {
            want.search = dns_default_search()
        }
        let mutable conf = dns_read_config(tt.name)
        if conf.err != nil {
            t.common.fatal(conf.err)
        }
        conf.mtime = time::Time {}
        if not reflect::deep_equal(conf, &want) {
            t.common.errorf("%s:\ngot: %+v\nwant: %+v", tt.name, conf, want)
        }
    }
}

export function test_dns_read_missing_file(mutable t: &testing::T) {
    let orig_get_hostname = get_hostname
    defer function() {
        get_hostname = orig_get_hostname
    }()
    get_hostname = function() -> (string, Error) {
        return ("host.domain.local", nil)
    }
    let mutable conf = dns_read_config("a-nonexistent-file")
    if not os::is_not_exist(conf.err) {
        t.common.errorf("missing resolv.conf:\ngot: %v\nwant: %v", conf.err, fs::err_not_exist)
    }
    conf.err = nil
    let want = &DnsConfig { servers: default_ns, ndots: 1, timeout: 5 * time::SECOND, attempts: 2, search: ["domain.local."] }
    if not reflect::deep_equal(conf, want) {
        t.common.errorf("missing resolv.conf:\ngot: %+v\nwant: %+v", conf, want)
    }
}

let dns_default_search_tests: [struct { name: string, err: Error, want: [string] }] = [
    struct { name: string, err: Error, want: [string] } { name: "host.long.domain.local", want: ["long.domain.local."] },
    struct { name: string, err: Error, want: [string] } { name: "host.local", want: ["local."] },
    struct { name: string, err: Error, want: [string] } { name: "host", want: nil },
    struct { name: string, err: Error, want: [string] } { name: "host.domain.local", err: errors::new("errored"), want: nil },
    struct { name: string, err: Error, want: [string] } { name: "foo.", want: nil }
]

export function test_dns_default_search(mutable t: &testing::T) {
    let orig_get_hostname = get_hostname
    defer function() {
        get_hostname = orig_get_hostname
    }()
    for tt in dns_default_search_tests {
        get_hostname = function() -> (string, Error) {
            return (tt.name, tt.err)
        }
        let got = dns_default_search()
        if not slices::equal(got, tt.want) {
            t.common.errorf("dnsDefaultSearch with hostname %q and error %+v = %q, wanted %q", tt.name, tt.err, got, tt.want)
        }
    }
}

export function test_dns_name_length(mutable t: &testing::T) {
    let orig_get_hostname = get_hostname
    defer function() {
        get_hostname = orig_get_hostname
    }()
    get_hostname = function() -> (string, Error) {
        return ("host.domain.local", nil)
    }
    let mutable char63 = ""
    {
        let mutable i = 0
        while i < 63 {
            char63 += "a"
            i += 1
        }
    }
    let long_domain = strings::repeat(char63 + ".", 5) + "example"
    for tt in dns_read_config_tests {
        let mutable conf = dns_read_config(tt.name)
        if conf.err != nil {
            t.common.fatal(conf.err)
        }
        let mutable suffix_list = tt.want.search
        if suffix_list.length() == 0 {
            suffix_list = dns_default_search()
        }
        let mutable shortest_suffix: integer = 0
        for suffix in suffix_list {
            if shortest_suffix == 0 or suffix.length() < shortest_suffix {
                shortest_suffix = suffix.length()
            }
        }
        let mutable long_name = long_domain[long_domain.length() - 254 + 1 + shortest_suffix..]
        if long_name[0] == '.' or long_name[1] == '.' {
            long_name = "aa." + long_name[3..]
        }
        for fqdn in conf.name_list(long_name) {
            if fqdn.length() > 254 {
                t.common.errorf("got %d; want less than or equal to 254", fqdn.length())
            }
        }
        let unsuffixable = "a." + long_name[1..]
        let unsuffixable_results = conf.name_list(unsuffixable)
        if unsuffixable_results.length() != 1 {
            t.common.errorf("suffixed names %v; want []", unsuffixable_results[1..])
        }
        let too_long = "a." + long_domain
        let too_long_results = conf.name_list(too_long)
        if too_long_results != nil {
            t.common.errorf("suffixed names %v; want nil", too_long_results)
        }
    }
}
