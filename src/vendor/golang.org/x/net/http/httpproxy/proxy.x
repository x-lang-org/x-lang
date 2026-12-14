// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package httpproxy provides support for HTTP proxy determination
// based on environment variables, as provided by
// [net/http.ProxyFromEnvironment] function.
//
// The API is not subject to the Go 1 compatibility promise and may change at
// any time.

// Translated from go1.27.5 src/vendor/golang.org/x/net/http/httpproxy/proxy.go
module httpproxy

import errors
import fmt
import net
import net.netip
import net.url
import os
import strings
import unicode.utf8
import "golang.org/x/net/idna"

// Config holds configuration for HTTP proxy settings. See
// FromEnvironment for details.
export struct Config {
    export http_proxy: string,
    export https_proxy: string,
    export no_proxy: string,
    export cgi: boolean,
}

// Config_inner holds the parsed configuration for HTTP proxy settings.
struct Config_inner {
    export config: Config,
    https_proxy: &url::URL,
    http_proxy: &url::URL,
    ip_matchers: [Matcher],
    domain_matchers: [Matcher],
}

export function (self_recv: &Config_inner).proxy_func() -> (&url::URL) -> (&url::URL, Error) {
    return self_recv.config.proxy_func()
}

// from_environment returns a Config instance populated from the
// environment variables HTTP_PROXY, HTTPS_PROXY and NO_PROXY (or the
// lowercase versions thereof).
// The environment values may be either a complete URL or a
// "host[:port]", in which case the "http" scheme is assumed. An error
// is returned if the value is a different form.
export function from_environment() -> &Config {
    return &Config {
        http_proxy: get_env_any("HTTP_PROXY", "http_proxy"),
        https_proxy: get_env_any("HTTPS_PROXY", "https_proxy"),
        no_proxy: get_env_any("NO_PROXY", "no_proxy"),
        cgi: os::getenv("REQUEST_METHOD") != "",
    }
}

function get_env_any(names: [string]...) -> string {
    for n in names {
        {
            let val = os::getenv(n)
            if val != "" {
                return val
            }
        }
    }
    return ""
}

// Config.proxy_func returns a function that determines the proxy URL to use for
// a given request URL. Changing the contents of cfg will not affect
// proxy functions created earlier.
// A nil URL and nil error are returned if no proxy is defined in the
// environment, or a proxy should not be used for the given request, as
// defined by NO_PROXY.
// As a special case, if reqURL.Host is "localhost" or a loopback address
// (with or without a port number), then a nil URL and nil error will be returned.
export function (cfg: &Config).proxy_func() -> (&url::URL) -> (&url::URL, Error) {
    let mutable cfg1 = &Config_inner { config: *cfg }
    cfg1.init()
    return cfg1.proxy_for_url
}

function (mutable cfg: &Config_inner).proxy_for_url(req_url: &url::URL) -> (&url::URL, Error) {
    let mutable proxy: &url::URL = nil
    if req_url.scheme == "https" {
        proxy = cfg.https_proxy
    } else if req_url.scheme == "http" {
        proxy = cfg.http_proxy
        if proxy != nil and cfg.config.cgi {
            return (nil, errors::new("refusing to use HTTP_PROXY value in CGI environment; see golang.org/s/cgihttpproxy"))
        }
    }
    if proxy == nil {
        return (nil, nil)
    }
    if not cfg.use_proxy(canonical_addr(req_url)) {
        return (nil, nil)
    }
    return (proxy, nil)
}

function parse_proxy(proxy: string) -> (&url::URL, Error) {
    if proxy == "" {
        return (nil, nil)
    }
    let (proxy_url, err) = url::parse(proxy)
    if err != nil or proxy_url.scheme == "" or proxy_url.host == "" {
        {
            let (proxy_url, err) = url::parse("http://" + proxy)
            if err == nil {
                return (proxy_url, nil)
            }
        }
    }
    if err != nil {
        return (nil, fmt::errorf("invalid proxy address %q: %v", proxy, err))
    }
    return (proxy_url, nil)
}

// Config.use_proxy reports whether requests to addr should use a proxy,
// according to the NO_PROXY or no_proxy environment variable.
// addr is always a canonicalAddr with a host and port.
function (cfg: &Config_inner).use_proxy(mutable addr: string) -> boolean {
    if addr.length() == 0 {
        return true
    }
    let (host, port, mutable err) = net::split_host_port(addr)
    if err != nil {
        return false
    }
    if host == "localhost" {
        return false
    }
    let mutable nip = netip::Addr {}
    (nip, err) = netip::parse_addr(host)
    let mutable ip: net::IP = nil
    if err == nil {
        ip = nip.as_slice() as net::IP
        if ip.is_loopback() {
            return false
        }
    }
    addr = strings::to_lower(strings::trim_space(host))
    if ip != nil {
        for m in cfg.ip_matchers {
            if m.match(addr, port, ip) {
                return false
            }
        }
    }
    for m in cfg.domain_matchers {
        if m.match(addr, port, ip) {
            return false
        }
    }
    return true
}

function (mutable c: &Config_inner).init() {
    {
        let (parsed, err) = parse_proxy(c.config.http_proxy)
        if err == nil {
            c.http_proxy = parsed
        }
    }
    {
        let (parsed, err) = parse_proxy(c.config.https_proxy)
        if err == nil {
            c.https_proxy = parsed
        }
    }
    for p in strings::split(c.config.no_proxy, ",") {
        p = strings::to_lower(strings::trim_space(p))
        if p.length() == 0 {
            continue
        }
        if p == "*" {
            c.ip_matchers = [AllMatch {}]
            c.domain_matchers = [AllMatch {}]
            return
        }
        {
            let (_, pnet, err) = net::parse_cidr(p)
            if err == nil {
                c.ip_matchers = c.ip_matchers.appending(CidrMatch { cidr: pnet })
                continue
            }
        }
        let (mutable phost, pport, err) = net::split_host_port(p)
        if err == nil {
            if phost.length() == 0 {
                continue
            }
            if phost[0] == '[' and phost[phost.length() - 1] == ']' {
                phost = phost[1..<phost.length() - 1]
            }
        } else {
            phost = p
        }
        {
            let pip = net::parse_ip(phost)
            if pip != nil {
                c.ip_matchers = c.ip_matchers.appending(IpMatch { ip: pip, port: pport })
                continue
            }
        }
        if phost.length() == 0 {
            continue
        }
        if strings::has_prefix(phost, "*.") {
            phost = phost[1..]
        }
        let mutable match_host = false
        if phost[0] != '.' {
            match_host = true
            phost = "." + phost
        }
        {
            let (v, err) = idna_ascii(phost)
            if err == nil {
                phost = v
            }
        }
        c.domain_matchers = c.domain_matchers.appending(DomainMatch { host: phost, port: pport, match_host: match_host })
    }
}

let port_map = { "http": "80", "https": "443", "socks5": "1080" }

// canonical_addr returns url.Host but always with a ":port" suffix
function canonical_addr(mutable url: &url::URL) -> string {
    let mutable addr = url.hostname()
    {
        let (v, err) = idna_ascii(addr)
        if err == nil {
            addr = v
        }
    }
    let mutable port = url.port()
    if port == "" {
        port = port_map[url.scheme]
    }
    return net::join_host_port(addr, port)
}

// Given a string of the form "host", "host:port", or "[ipv6::address]:port",
// return true if the string includes a port.
function has_port(s: string) -> boolean {
    return strings::last_index(s, ":") > strings::last_index(s, "]")
}

function idna_ascii(v: string) -> (string, Error) {
    if is_ascii(v) {
        return (v, nil)
    }
    return idna::lookup.to_ascii(v)
}

function is_ascii(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] >= utf8::RUNE_SELF {
                return false
            }
            i += 1
        }
    }
    return true
}

// Matcher represents the matching rule for a given value in the NO_PROXY list
interface Matcher {
    private function match(host: string, port: string, ip: net::IP) -> boolean
}

// AllMatch matches on all possible inputs
struct AllMatch {}

function (a: AllMatch).match(host: string, port: string, ip: net::IP) -> boolean {
    return true
}

struct CidrMatch {
    cidr: &net::IPNet,
}

function (mutable m: CidrMatch).match(host: string, port: string, ip: net::IP) -> boolean {
    return m.cidr.contains(ip)
}

struct IpMatch {
    ip: net::IP,
    port: string,
}

function (m: IpMatch).match(host: string, port: string, ip: net::IP) -> boolean {
    if m.ip.equal(ip) {
        return m.port == "" or m.port == port
    }
    return false
}

struct DomainMatch {
    host: string,
    port: string,
    match_host: boolean,
}

function (m: DomainMatch).match(host: string, port: string, ip: net::IP) -> boolean {
    if ip != nil {
        return false
    }
    if strings::has_suffix(host, m.host) or (m.match_host and host == m.host[1..]) {
        return m.port == "" or m.port == port
    }
    return false
}
