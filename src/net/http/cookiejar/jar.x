// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cookiejar implements an in-memory [RFC 6265]-compliant [http.CookieJar].
//
// [RFC 6265]: https://www.rfc-editor.org/info/rfc6265

// Translated from go1.27.5 src/net/http/cookiejar/jar.go
module cookiejar

import cmp
import errors
import fmt
import net
import net.http
import net.http.internal.ascii
import net.netip
import net.url
import slices
import strings
import sync
import time

// PublicSuffixList provides the public suffix of a domain. For example:
// - the public suffix of "example.com" is "com",
// - the public suffix of "foo1.foo2.foo3.co.uk" is "co.uk", and
// - the public suffix of "bar.pvt.k12.ma.us" is "pvt.k12.ma.us".
// Implementations of PublicSuffixList must be safe for concurrent use by
// multiple tasks.
// An implementation that always returns "" is valid and may be useful for
// testing but it is not secure: it means that the HTTP server for foo.com can
// set a cookie for bar.com.
// A public suffix list implementation is in the package
// [golang.org/x/net/publicsuffix].
export interface PublicSuffixList {
    function public_suffix(domain: string) -> string
    function string() -> string
}

// Options are the options for creating a new `Jar`.
export struct Options {
    export public_suffix_list: PublicSuffixList,
}

// Jar implements the [net/http.CookieJar] interface.
export struct Jar {
    ps_list: PublicSuffixList,
    mu: sync::Mutex,
    entries: {string: {string: Entry}},
    next_seq_num: uint64,
}

// new returns a new cookie jar. A nil `&Options` is equivalent to a zero
// Options.
export function new(o: &Options) -> (&Jar, Error) {
    let mutable jar = &Jar { entries: ({string: {string: Entry}})::new() }
    if o != nil {
        jar.ps_list = o.public_suffix_list
    }
    return (jar, nil)
}

// Entry is the internal representation of a cookie.
// This struct type is not used outside of this package per se, but the exported
// fields are those of RFC 6265.
struct Entry {
    export name: string,
    export value: string,
    export quoted: boolean,
    export domain: string,
    export path: string,
    export same_site: string,
    export secure: boolean,
    export http_only: boolean,
    export persistent: boolean,
    export host_only: boolean,
    export expires: time::Time,
    export creation: time::Time,
    export last_access: time::Time,
    seq_num: uint64,
}

// Entry.id returns the domain;path;name triple of e as an id.
function (e: &Entry).id() -> string {
    return fmt::sprintf("%s;%s;%s", e.domain, e.path, e.name)
}

// Entry.should_send determines whether e's cookie qualifies to be included in a
// request to host/path. It is the caller's responsibility to check if the
// cookie is expired.
function (mutable e: &Entry).should_send(https: boolean, host: string, path: string) -> boolean {
    return e.domain_match(host) and e.path_match(path) and e.secure_match(https)
}

// Entry.domain_match checks whether e's Domain allows sending e back to host.
// It differs from "domain-match" of RFC 6265 section 5.1.3 because we treat
// a cookie with an IP address in the Domain always as a host cookie.
function (e: &Entry).domain_match(host: string) -> boolean {
    if e.domain == host {
        return true
    }
    return not e.host_only and has_dot_suffix(host, e.domain)
}

// Entry.path_match implements "path-match" according to RFC 6265 section 5.1.4.
function (e: &Entry).path_match(request_path: string) -> boolean {
    if request_path == e.path {
        return true
    }
    if strings::has_prefix(request_path, e.path) {
        if e.path[e.path.length() - 1] == '/' {
            return true
        } else if request_path[e.path.length()] == '/' {
            return true
        }
    }
    return false
}

// Entry.secure_match checks whether a cookie should be sent based on the protocol
// and the Secure flag. Localhost is considered a secure origin regardless
// of protocol, matching browser behavior.
function (e: &Entry).secure_match(https: boolean) -> boolean {
    if not e.secure {
        return true
    }
    if https {
        return true
    }
    if is_localhost(e.domain) {
        return true
    }
    let (ip, err) = netip::parse_addr(e.domain)
    if err == nil and ip.is_loopback() {
        return true
    }
    return false
}

function is_localhost(mutable host: string) -> boolean {
    host = strings::trim_suffix(host, ".")
    {
        let idx = strings::last_index(host, ".")
        if idx >= 0 {
            host = host[idx + 1..]
        }
    }
    return ascii::equal_fold(host, "localhost")
}

// has_dot_suffix reports whether s ends in "."+suffix.
function has_dot_suffix(s: string, suffix: string) -> boolean {
    return s.length() > suffix.length() and s[s.length() - suffix.length() - 1] == '.' and s[s.length() - suffix.length()..] == suffix
}

// Jar.cookies implements the Cookies method of the `http::CookieJar` interface.
// It returns an empty slice if the URL's scheme is not HTTP or HTTPS.
export function (mutable j: &Jar).cookies(u: &url::URL) -> [&http::Cookie] {
    return j.cookies_inner(u, time::now())
}

// Jar.cookies_inner is like Cookies but takes the current time as a parameter.
function (mutable j: &Jar).cookies_inner(u: &url::URL, now: time::Time) -> [&http::Cookie] {
    let mutable cookies: [&http::Cookie] = nil
    if u.scheme != "http" and u.scheme != "https" {
        return cookies
    }
    let (host, err) = canonical_host(u.host)
    if err != nil {
        return cookies
    }
    let key = jar_key(host, j.ps_list)
    j.mu.lock()
    defer j.mu.unlock()
    let mutable submap = j.entries[key]
    if submap == nil {
        return cookies
    }
    let https = u.scheme == "https"
    let mutable path = u.path
    if path == "" {
        path = "/"
    }
    let mutable modified = false
    let mutable selected: [Entry] = nil
    for (id, e) in submap {
        if e.persistent and not e.expires.after(now) {
            submap.remove(id)
            modified = true
            continue
        }
        if not e.should_send(https, host, path) {
            continue
        }
        e.last_access = now
        submap[id] = e
        selected = selected.appending(e)
        modified = true
    }
    if modified {
        if submap.length() == 0 {
            j.entries.remove(key)
        } else {
            j.entries[key] = submap
        }
    }
    slices::sort_func(selected, function(a: Entry, b: Entry) -> integer {
        {
            let r = cmp::compare(b.path, a.path)
            if r != 0 {
                return r
            }
        }
        {
            let r = a.creation.compare(b.creation)
            if r != 0 {
                return r
            }
        }
        return cmp::compare(a.seq_num, b.seq_num)
    })
    for e in selected {
        cookies = cookies.appending(&http::Cookie { name: e.name, value: e.value, quoted: e.quoted })
    }
    return cookies
}

// Jar.set_cookies implements the SetCookies method of the `http::CookieJar` interface.
// It does nothing if the URL's scheme is not HTTP or HTTPS.
export function (mutable j: &Jar).set_cookies(u: &url::URL, cookies: [&http::Cookie]) {
    j.set_cookies_inner(u, cookies, time::now())
}

// Jar.set_cookies_inner is like SetCookies but takes the current time as parameter.
function (mutable j: &Jar).set_cookies_inner(u: &url::URL, cookies: [&http::Cookie], now: time::Time) {
    if cookies.length() == 0 {
        return
    }
    if u.scheme != "http" and u.scheme != "https" {
        return
    }
    let (host, err) = canonical_host(u.host)
    if err != nil {
        return
    }
    let key = jar_key(host, j.ps_list)
    let def_path = default_path(u.path)
    j.mu.lock()
    defer j.mu.unlock()
    let mutable submap = j.entries[key]
    let mutable modified = false
    for cookie in cookies {
        let (mutable e, remove, err) = j.new_entry(cookie, now, def_path, host)
        if err != nil {
            continue
        }
        let id = e.id()
        if remove {
            if submap != nil {
                {
                    let (_, ok) = submap[id]
                    if ok {
                        submap.remove(id)
                        modified = true
                    }
                }
            }
            continue
        }
        if submap == nil {
            submap = ({string: Entry})::new()
        }
        {
            let (old, ok) = submap[id]
            if ok {
                e.creation = old.creation
                e.seq_num = old.seq_num
            } else {
                e.creation = now
                e.seq_num = j.next_seq_num
                j.next_seq_num += 1
            }
        }
        e.last_access = now
        submap[id] = e
        modified = true
    }
    if modified {
        if submap.length() == 0 {
            j.entries.remove(key)
        } else {
            j.entries[key] = submap
        }
    }
}

// canonical_host strips port from host if present and returns the canonicalized
// host name.
function canonical_host(mutable host: string) -> (string, Error) {
    let mutable err: Error = nil
    if has_port(host) {
        (host, _, err) = net::split_host_port(host)
        if err != nil {
            return ("", err)
        }
    }
    host = strings::trim_suffix(host, ".")
    let mutable encoded: string = ""
    (encoded, err) = to_ascii(host)
    if err != nil {
        return ("", err)
    }
    let (lower, _) = ascii::to_lower(encoded)
    return (lower, nil)
}

// has_port reports whether host contains a port number. host may be a host
// name, an IPv4 or an IPv6 address.
function has_port(host: string) -> boolean {
    let colons = strings::count(host, ":")
    if colons == 0 {
        return false
    }
    if colons == 1 {
        return true
    }
    return host[0] == '[' and strings::contains(host, "]:")
}

// jar_key returns the key to use for a jar.
function jar_key(host: string, psl: PublicSuffixList) -> string {
    if is_ip(host) {
        return host
    }
    let mutable i: integer = 0
    if psl == nil {
        i = strings::last_index(host, ".")
        if i <= 0 {
            return host
        }
    } else {
        let suffix = psl.public_suffix(host)
        if suffix == host {
            return host
        }
        i = host.length() - suffix.length()
        if i <= 0 or host[i - 1] != '.' {
            return host
        }
    }
    let prev_dot = strings::last_index(host[..<i - 1], ".")
    return host[prev_dot + 1..]
}

// is_ip reports whether host is an IP address.
function is_ip(host: string) -> boolean {
    if strings::contains_any(host, ":%") {
        return true
    }
    return net::parse_ip(host) != nil
}

// default_path returns the directory part of a URL's path according to
// RFC 6265 section 5.1.4.
function default_path(path: string) -> string {
    if path.length() == 0 or path[0] != '/' {
        return "/"
    }
    let i = strings::last_index(path, "/")
    if i == 0 {
        return "/"
    }
    return path[..<i]
}

// Jar.new_entry creates an entry from an http.Cookie c. now is the current time and
// is compared to c.Expires to determine deletion of c. defPath and host are the
// default-path and the canonical host name of the URL c was received from.
// remove records whether the jar should delete this cookie, as it has already
// expired with respect to now. In this case, e may be incomplete, but it will
// be valid to call e.id (which depends on e's Name, Domain and Path).
// A malformed c.Domain will result in an error.
function (mutable j: &Jar).new_entry(c: &http::Cookie, now: time::Time, def_path: string, host: string) -> (Entry, boolean, Error) {
    let mutable e = Entry {}
    let mutable err: Error = nil
    e.name = c.name
    if c.path == "" or c.path[0] != '/' {
        e.path = def_path
    } else {
        e.path = c.path
    }
    (e.domain, e.host_only, err) = j.domain_and_type(host, c.domain)
    if err != nil {
        return (e, false, err)
    }
    if c.max_age < 0 {
        return (e, true, nil)
    } else if c.max_age > 0 {
        e.expires = now.add((c.max_age as time::Duration) * time::SECOND)
        e.persistent = true
    } else {
        if c.expires.is_zero() {
            e.expires = end_of_time
            e.persistent = false
        } else {
            if not c.expires.after(now) {
                return (e, true, nil)
            }
            e.expires = c.expires
            e.persistent = true
        }
    }
    e.value = c.value
    e.quoted = c.quoted
    e.secure = c.secure
    e.http_only = c.http_only
    when c.same_site is {
        http::SAME_SITE_DEFAULT_MODE => {
            e.same_site = "SameSite"
        }
        http::SAME_SITE_STRICT_MODE => {
            e.same_site = "SameSite=Strict"
        }
        http::SAME_SITE_LAX_MODE => {
            e.same_site = "SameSite=Lax"
        }
    }
    return (e, false, nil)
}

let err_illegal_domain = errors::new("cookiejar: illegal cookie domain attribute")

let err_malformed_domain = errors::new("cookiejar: malformed cookie domain attribute")

// end_of_time is the time when session (non-persistent) cookies expire.
// This instant is representable in most date/time formats (not just
// Go's time.Time) and should be far enough in the future.
let end_of_time = time::date(9999, 12, 31, 23, 59, 59, 0, time::utc)

// Jar.domain_and_type determines the cookie's domain and hostOnly attribute.
function (j: &Jar).domain_and_type(host: string, mutable domain: string) -> (string, boolean, Error) {
    if domain == "" {
        return (host, true, nil)
    }
    if is_ip(host) {
        if host != domain {
            return ("", false, err_illegal_domain)
        }
        return (host, true, nil)
    }
    domain = strings::trim_prefix(domain, ".")
    if domain.length() == 0 or domain[0] == '.' {
        return ("", false, err_malformed_domain)
    }
    let mutable is_ascii: boolean = false
    (domain, is_ascii) = ascii::to_lower(domain)
    if not is_ascii {
        return ("", false, err_malformed_domain)
    }
    if domain[domain.length() - 1] == '.' {
        return ("", false, err_malformed_domain)
    }
    if j.ps_list != nil {
        {
            let ps = j.ps_list.public_suffix(domain)
            if ps != "" and not has_dot_suffix(domain, ps) {
                if host == domain {
                    return (host, true, nil)
                }
                return ("", false, err_illegal_domain)
            }
        }
    }
    if host != domain and not has_dot_suffix(host, domain) {
        return ("", false, err_illegal_domain)
    }
    return (domain, false, nil)
}
