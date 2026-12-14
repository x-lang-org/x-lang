// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/conf_test.go
module net

import io.fs
import os
import testing
import time

struct NssHostTest {
    host: string,
    localhost: string,
    want: HostLookupOrder,
}

function nss_str(mutable t: &testing::T, s: string) -> &NssConf {
    let (mutable f, err) = os::create_temp(t.common.temp_dir(), "nss")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = f.write_string(s)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    return parse_nss_conf_file(f.name())
}

// represents a dnsConfig returned by parsing a nonexistent resolv.conf
let default_resolv_conf = &DnsConfig { servers: default_ns, ndots: 1, timeout: 5, attempts: 2, err: fs::err_not_exist }

export function test_conf_host_lookup_order(mutable t: &testing::T) {
    if NET_GO_BUILD_TAG {
        t.common.skip("skipping test because net package built with netgo tag")
    }
    if not CGO_AVAILABLE {
        t.common.skip("skipping test because cgo resolver not available")
    }
    let tests: [struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] }] = [struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "force",
        c: &Conf { prefer_cgo: true, net_cgo: true },
        resolv: default_resolv_conf,
        nss: nss_str(t, "foo: bar"),
        host_tests: [NssHostTest { host: "foo.local", localhost: "myhostname", want: HOST_LOOKUP_CGO }, NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "netgo_dns_before_files",
        c: &Conf { net_go: true },
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns files"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "netgo_fallback_on_cgo",
        c: &Conf { net_go: true },
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns files something_custom"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "ubuntu_trusty_avahi",
        c: &Conf { mdns_test: MDNS_ASSUME_DOES_NOT_EXIST },
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: files mdns4_minimal [NOTFOUND=return] dns mdns4"),
        host_tests: [
            NssHostTest { host: "foo.local", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "foo.local.", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "foo.LOCAL", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "foo.LOCAL.", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }
        ],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "freebsdlinux_no_resolv_conf",
        c: &Conf { goos: "freebsd" },
        resolv: default_resolv_conf,
        nss: nss_str(t, "foo: bar"),
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_no_resolv_conf",
        c: &Conf { goos: "openbsd" },
        resolv: default_resolv_conf,
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "solaris_no_nsswitch",
        c: &Conf { goos: "solaris" },
        resolv: default_resolv_conf,
        nss: &NssConf { err: fs::err_not_exist },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_bind_file",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: ["bind", "file"] },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }, NssHostTest { host: "foo.local", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_file_bind",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: ["file", "bind"] },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_bind",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: ["bind"] },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_file",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: ["file"] },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_yp",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: ["file", "bind", "yp"] },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_two",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: ["file", "foo"] },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "openbsd_lookup_empty",
        c: &Conf { goos: "openbsd" },
        resolv: &DnsConfig { servers: default_ns, lookup: nil },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "linux_no_nsswitch.conf",
        c: &Conf { goos: "linux" },
        resolv: default_resolv_conf,
        nss: &NssConf { err: fs::err_not_exist },
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "linux_empty_nsswitch.conf",
        c: &Conf { goos: "linux" },
        resolv: default_resolv_conf,
        nss: nss_str(t, ""),
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "files_mdns_dns",
        c: &Conf { mdns_test: MDNS_ASSUME_DOES_NOT_EXIST },
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: files mdns dns"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }, NssHostTest { host: "x.local", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "dns_special_hostnames",
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS }, NssHostTest { host: "x\\.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }, NssHostTest { host: "foo.com%en0", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "mdns_allow",
        c: &Conf { mdns_test: MDNS_ASSUME_EXISTS },
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: files mdns dns"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }, NssHostTest { host: "x.local", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "files_dns",
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: files dns"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }, NssHostTest { host: "x", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }, NssHostTest { host: "x.local", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "dns_files",
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns files"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }, NssHostTest { host: "x", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }, NssHostTest { host: "x.local", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "something_custom",
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns files something_custom"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "myhostname",
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: files dns myhostname"),
        host_tests: [
            NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS },
            NssHostTest { host: "myhostname", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "myHostname", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "myhostname.dot", localhost: "myhostname.dot", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "myHostname.dot", localhost: "myhostname.dot", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "_gateway", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "_Gateway", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "_outbound", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "_Outbound", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "localhost", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "Localhost", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "anything.localhost", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "Anything.localhost", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "localhost.localdomain", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "Localhost.Localdomain", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "anything.localhost.localdomain", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "Anything.Localhost.Localdomain", localhost: "myhostname", want: HOST_LOOKUP_CGO },
            NssHostTest { host: "somehostname", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }
        ],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "ubuntu14.04.02",
        c: &Conf { mdns_test: MDNS_ASSUME_DOES_NOT_EXIST },
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: files myhostname mdns4_minimal [NOTFOUND=return] dns mdns4"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }, NssHostTest { host: "somehostname", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }, NssHostTest { host: "myhostname", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "debian_squeeze",
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns [success=return notfound=continue unavail=continue tryagain=continue] files [notfound=return]"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }, NssHostTest { host: "somehostname", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "resolv.conf-unknown",
        c: &Conf {},
        resolv: &DnsConfig { servers: default_ns, ndots: 1, timeout: 5, attempts: 2, unknown_opt: true },
        nss: nss_str(t, "foo: bar"),
        host_tests: [NssHostTest { host: "google.com", localhost: "myhostname", want: HOST_LOOKUP_CGO }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "resolver-prefergo",
        resolver: &Resolver { prefer_go: true },
        c: &Conf { prefer_cgo: true, net_cgo: true },
        resolv: default_resolv_conf,
        nss: nss_str(t, ""),
        host_tests: [NssHostTest { host: "localhost", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "unknown-source",
        resolver: &Resolver { prefer_go: true },
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: resolve files"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "dns-among-unknown-sources",
        resolver: &Resolver { prefer_go: true },
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: mymachines files dns"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_FILES_DNS }],
    }, struct { name: string, c: &Conf, nss: &NssConf, resolver: &Resolver, resolv: &DnsConfig, host_tests: [NssHostTest] } {
        name: "dns-among-unknown-sources-2",
        resolver: &Resolver { prefer_go: true },
        c: &Conf {},
        resolv: default_resolv_conf,
        nss: nss_str(t, "hosts: dns mymachines files"),
        host_tests: [NssHostTest { host: "x.com", localhost: "myhostname", want: HOST_LOOKUP_DNS_FILES }],
    }]
    let orig_get_hostname = get_hostname
    defer function() {
        get_hostname = orig_get_hostname
    }()
    defer set_system_nss(get_system_nss(), 0)
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    for tt in tests {
        if not conf.force_update_conf(tt.resolv, distant_future) {
            t.common.errorf("%s: failed to change resolv config", tt.name)
        }
        for ht in tt.host_tests {
            get_hostname = function() -> (string, Error) {
                return (ht.localhost, nil)
            }
            set_system_nss(tt.nss, time::HOUR)
            let (got_order, _) = tt.c.host_lookup_order(tt.resolver, ht.host)
            if got_order != ht.want {
                t.common.errorf("%s: hostLookupOrder(%q) = %v; want %v", tt.name, ht.host, got_order, ht.want)
            }
        }
    }
}

export function test_addr_lookup_order(mutable t: &testing::T) {
    if NET_GO_BUILD_TAG {
        t.common.skip("skipping test because net package built with netgo tag")
    }
    if not CGO_AVAILABLE {
        t.common.skip("skipping test because cgo resolver not available")
    }
    defer set_system_nss(get_system_nss(), 0)
    let (mutable c, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer c.teardown()
    if not c.force_update_conf(default_resolv_conf, time::now().add(time::HOUR)) {
        t.common.fatal("failed to change resolv config")
    }
    set_system_nss(nss_str(t, "hosts: files myhostname dns"), time::HOUR)
    let mutable cnf = &Conf {}
    let (mutable order, _) = cnf.addr_lookup_order(nil, "192.0.2.1")
    if order != HOST_LOOKUP_CGO {
        t.common.errorf("addrLookupOrder returned: %v, want cgo", order)
    }
    set_system_nss(nss_str(t, "hosts: files mdns4 dns"), time::HOUR)
    (order, _) = cnf.addr_lookup_order(nil, "192.0.2.1")
    if order != HOST_LOOKUP_CGO {
        t.common.errorf("addrLookupOrder returned: %v, want cgo", order)
    }
}

function set_system_nss(nss: &NssConf, add_dur: time::Duration) {
    nss_config.mu.lock()
    nss_config.nss_conf = nss
    nss_config.mu.unlock()
    nss_config.acquire_sema()
    nss_config.last_checked = time::now().add(add_dur)
    nss_config.release_sema()
}

export function test_system_conf(t: &testing::T) {
    system_conf()
}
