// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/conf.go
module net

import errors
import internal.bytealg
import internal.godebug
import internal.stringslite
import io.fs
import os
import runtime
import sync

// Conf is used to determine name resolution configuration.
struct Conf {
    net_go: boolean,
    net_cgo: boolean,
    dns_debug_level: integer,
    prefer_cgo: boolean,
    goos: string,
    mdns_test: MdnsTest,
}

// MdnsTest is for testing only.
type MdnsTest = integer

const MDNS_FROM_SYSTEM: MdnsTest = 0

const MDNS_ASSUME_EXISTS: MdnsTest = 1

const MDNS_ASSUME_DOES_NOT_EXIST: MdnsTest = 2

let mutable conf_once: sync::Once

let mutable conf_val = &Conf { goos: runtime::GOOS }

// system_conf returns the machine's network configuration.
function system_conf() -> &Conf {
    conf_once.do(init_conf_val)
    return conf_val
}

// init_conf_val initializes confVal based on the environment
// that will not change during program execution.
function init_conf_val() {
    let (dns_mode, debug_level) = go_debug_net_dns()
    conf_val.net_go = NET_GO_BUILD_TAG or dns_mode == "go"
    conf_val.net_cgo = NET_CGO_BUILD_TAG or dns_mode == "cgo"
    conf_val.dns_debug_level = debug_level
    if conf_val.dns_debug_level > 0 {
        defer function() {
            if conf_val.dns_debug_level > 1 {
                println("go package net: confVal.netCgo =", conf_val.net_cgo, " netGo =", conf_val.net_go)
            }
            if dns_mode != "go" and dns_mode != "cgo" and dns_mode != "" {
                println("go package net: GODEBUG=netdns contains an invalid dns mode, ignoring it")
            }
            when {
                NET_GO_BUILD_TAG or not CGO_AVAILABLE => {
                    if dns_mode == "cgo" {
                        println("go package net: ignoring GODEBUG=netdns=cgo as the binary was compiled without support for the cgo resolver")
                    } else {
                        println("go package net: using the Go DNS resolver")
                    }
                }
                NET_CGO_BUILD_TAG => {
                    if dns_mode == "go" {
                        println("go package net: GODEBUG setting forcing use of the Go resolver")
                    } else {
                        println("go package net: using the cgo DNS resolver")
                    }
                }
                _ => {
                    if dns_mode == "go" {
                        println("go package net: GODEBUG setting forcing use of the Go resolver")
                    } else if dns_mode == "cgo" {
                        println("go package net: GODEBUG setting forcing use of the cgo resolver")
                    } else {
                        println("go package net: dynamic selection of DNS resolver")
                    }
                }
            }
        }()
    }
    conf_val.prefer_cgo = false
    if not CGO_AVAILABLE {
        return
    }
    if goos_prefers_cgo() {
        conf_val.prefer_cgo = true
        return
    }
    when runtime::GOOS is {
        "plan9" | "windows" | "js" | "wasip1" => {
            return
        }
    }
    let (_, local_domain_defined) = os::lookup_env("LOCALDOMAIN")
    if local_domain_defined or os::getenv("RES_OPTIONS") != "" or os::getenv("HOSTALIASES") != "" {
        conf_val.prefer_cgo = true
        return
    }
    if runtime::GOOS == "openbsd" and os::getenv("ASR_CONFIG") != "" {
        conf_val.prefer_cgo = true
        return
    }
}

// goos_prefers_cgo reports whether the GOOS value passed in prefers
// the cgo resolver.
function goos_prefers_cgo() -> boolean {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            return true
        }
        "darwin" | "ios" => {
            return true
        }
        "android" => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Conf.must_use_go_resolver reports whether a DNS lookup of any sort is
// required to use the go resolver. The provided Resolver is optional.
// This will report true if the cgo resolver is not available.
function (c: &Conf).must_use_go_resolver(mutable r: &Resolver) -> boolean {
    if not CGO_AVAILABLE {
        return true
    }
    if runtime::GOOS == "plan9" {
        if r == nil or r.dial == nil {
            return false
        }
    }
    return c.net_go or r.prefer_go_inner()
}

// Conf.addr_lookup_order determines which strategy to use to resolve addresses.
// The provided Resolver is optional. nil means to not consider its options.
// It also returns dnsConfig when it was used to determine the lookup order.
function (mutable c: &Conf).addr_lookup_order(r: &Resolver, addr: string) -> (HostLookupOrder, &DnsConfig) {
    let ret: HostLookupOrder = 0
    if c.dns_debug_level > 1 {
        defer function() {
            print("go package net: addrLookupOrder(", addr, ") = ", ret.string(), "\n")
        }()
    }
    return c.lookup_order(r, "")
}

// Conf.host_lookup_order determines which strategy to use to resolve hostname.
// The provided Resolver is optional. nil means to not consider its options.
// It also returns dnsConfig when it was used to determine the lookup order.
function (mutable c: &Conf).host_lookup_order(r: &Resolver, hostname: string) -> (HostLookupOrder, &DnsConfig) {
    let ret: HostLookupOrder = 0
    if c.dns_debug_level > 1 {
        defer function() {
            print("go package net: hostLookupOrder(", hostname, ") = ", ret.string(), "\n")
        }()
    }
    return c.lookup_order(r, hostname)
}

function (mutable c: &Conf).lookup_order(r: &Resolver, mutable hostname: string) -> (HostLookupOrder, &DnsConfig) {
    let mutable dns_conf: &DnsConfig = nil
    let mutable fallback_order: HostLookupOrder = 0
    let mutable can_use_cgo: boolean = false
    if c.must_use_go_resolver(r) {
        fallback_order = HOST_LOOKUP_FILES_DNS
        can_use_cgo = false
    } else if c.net_cgo {
        return (HOST_LOOKUP_CGO, nil)
    } else if c.prefer_cgo {
        return (HOST_LOOKUP_CGO, nil)
    } else {
        if bytealg::index_byte_string(hostname, '\\') != -1 or bytealg::index_byte_string(hostname, '%') != -1 {
            return (HOST_LOOKUP_CGO, nil)
        }
        fallback_order = HOST_LOOKUP_CGO
        can_use_cgo = true
    }
    when c.goos is {
        "windows" | "plan9" | "android" | "ios" => {
            return (fallback_order, nil)
        }
    }
    dns_conf = get_system_dns_config()
    if can_use_cgo and dns_conf.err != nil and not errors::is(dns_conf.err, fs::err_not_exist) and not errors::is(dns_conf.err, fs::err_permission) {
        return (HOST_LOOKUP_CGO, dns_conf)
    }
    if can_use_cgo and dns_conf.unknown_opt {
        return (HOST_LOOKUP_CGO, dns_conf)
    }
    if c.goos == "openbsd" {
        if errors::is(dns_conf.err, fs::err_not_exist) {
            return (HOST_LOOKUP_FILES, dns_conf)
        }
        let lookup = dns_conf.lookup
        if lookup.length() == 0 {
            return (HOST_LOOKUP_DNS_FILES, dns_conf)
        }
        if lookup.length() < 1 or lookup.length() > 2 {
            return (fallback_order, dns_conf)
        }
        when lookup[0] is {
            "bind" => {
                if lookup.length() == 2 {
                    if lookup[1] == "file" {
                        return (HOST_LOOKUP_DNS_FILES, dns_conf)
                    }
                    return (fallback_order, dns_conf)
                }
                return (HOST_LOOKUP_DNS, dns_conf)
            }
            "file" => {
                if lookup.length() == 2 {
                    if lookup[1] == "bind" {
                        return (HOST_LOOKUP_FILES_DNS, dns_conf)
                    }
                    return (fallback_order, dns_conf)
                }
                return (HOST_LOOKUP_FILES, dns_conf)
            }
            _ => {
                return (fallback_order, dns_conf)
            }
        }
    }
    hostname = stringslite::trim_suffix(hostname, ".")
    let nss = get_system_nss()
    let srcs = nss.sources["hosts"]
    if errors::is(nss.err, fs::err_not_exist) or (nss.err == nil and srcs.length() == 0) {
        if can_use_cgo and c.goos == "solaris" {
            return (HOST_LOOKUP_CGO, dns_conf)
        }
        return (HOST_LOOKUP_FILES_DNS, dns_conf)
    }
    if nss.err != nil {
        return (fallback_order, dns_conf)
    }
    let mutable has_dns_source: boolean = false
    let mutable has_dns_source_checked: boolean = false
    let mutable files_source: boolean = false
    let mutable dns_source: boolean = false
    let mutable first: string = ""
    for (i, src) in srcs {
        if src.source == "files" or src.source == "dns" {
            if can_use_cgo and not src.standard_criteria() {
                return (HOST_LOOKUP_CGO, dns_conf)
            }
            if src.source == "files" {
                files_source = true
            } else {
                has_dns_source = true
                has_dns_source_checked = true
                dns_source = true
            }
            if first == "" {
                first = src.source
            }
            continue
        }
        if can_use_cgo {
            when {
                hostname != "" and src.source == "myhostname" => {
                    if is_localhost(hostname) or is_gateway(hostname) or is_outbound(hostname) {
                        return (HOST_LOOKUP_CGO, dns_conf)
                    }
                    let (hn, err) = get_hostname()
                    if err != nil or strings_equal_fold(hostname, hn) {
                        return (HOST_LOOKUP_CGO, dns_conf)
                    }
                    continue
                }
                hostname != "" and stringslite::has_prefix(src.source, "mdns") => {
                    if strings_has_suffix_fold(hostname, ".local") {
                        return (HOST_LOOKUP_CGO, dns_conf)
                    }
                    let mutable have_mdns_allow: boolean = false
                    when c.mdns_test is {
                        MDNS_FROM_SYSTEM => {
                            let (_, err) = os::stat("/etc/mdns.allow")
                            if err != nil and not errors::is(err, fs::err_not_exist) {
                                return (HOST_LOOKUP_CGO, dns_conf)
                            }
                            have_mdns_allow = err == nil
                        }
                        MDNS_ASSUME_EXISTS => {
                            have_mdns_allow = true
                        }
                        MDNS_ASSUME_DOES_NOT_EXIST => {
                            have_mdns_allow = false
                        }
                    }
                    if have_mdns_allow {
                        return (HOST_LOOKUP_CGO, dns_conf)
                    }
                    continue
                }
                _ => {
                    return (HOST_LOOKUP_CGO, dns_conf)
                }
            }
        }
        if not has_dns_source_checked {
            has_dns_source_checked = true
            for v in srcs[i + 1..] {
                if v.source == "dns" {
                    has_dns_source = true
                    break
                }
            }
        }
        if not has_dns_source {
            dns_source = true
            if first == "" {
                first = "dns"
            }
        }
    }
    when {
        files_source and dns_source => {
            if first == "files" {
                return (HOST_LOOKUP_FILES_DNS, dns_conf)
            } else {
                return (HOST_LOOKUP_DNS_FILES, dns_conf)
            }
        }
        files_source => {
            return (HOST_LOOKUP_FILES, dns_conf)
        }
        dns_source => {
            return (HOST_LOOKUP_DNS, dns_conf)
        }
    }
    return (fallback_order, dns_conf)
}

let mutable netdns = godebug::new("netdns")

// go_debug_net_dns parses the value of the GODEBUG "netdns" value.
// The netdns value can be of the form:
// 1       // debug level 1
// 2       // debug level 2
// cgo     // use cgo for DNS lookups
// go      // use go for DNS lookups
// cgo+1   // use cgo for DNS lookups + debug level 1
// 1+cgo   // same
// cgo+2   // same, but debug level 2
// etc.
function go_debug_net_dns() -> (string, integer) {
    let mutable dns_mode: string = ""
    let mutable debug_level: integer = 0
    let go_debug = netdns.value()
    let parse_part = function(s: string) {
        if s == "" {
            return
        }
        if '0' <= s[0] and s[0] <= '9' {
            (debug_level, _, _) = dtoi(s)
        } else {
            dns_mode = s
        }
    }
    {
        let i = bytealg::index_byte_string(go_debug, '+')
        if i != -1 {
            parse_part(go_debug[..<i])
            parse_part(go_debug[i + 1..])
            return (dns_mode, debug_level)
        }
    }
    parse_part(go_debug)
    return (dns_mode, debug_level)
}

// is_localhost reports whether h should be considered a "localhost"
// name for the myhostname NSS module.
function is_localhost(h: string) -> boolean {
    return strings_equal_fold(h, "localhost") or strings_equal_fold(h, "localhost.localdomain") or strings_has_suffix_fold(h, ".localhost") or strings_has_suffix_fold(h, ".localhost.localdomain")
}

// is_gateway reports whether h should be considered a "gateway"
// name for the myhostname NSS module.
function is_gateway(h: string) -> boolean {
    return strings_equal_fold(h, "_gateway")
}

// is_outbound reports whether h should be considered an "outbound"
// name for the myhostname NSS module.
function is_outbound(h: string) -> boolean {
    return strings_equal_fold(h, "_outbound")
}
