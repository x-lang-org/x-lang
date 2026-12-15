// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/http/cookie.x
module http

import errors
import fmt
import internal.godebug
import log
import net
import net.http.internal.ascii
import net.textproto
import strconv
import strings
import time

let mutable httpcookiemaxnum = godebug::new("httpcookiemaxnum")

// A Cookie represents an HTTP cookie as sent in the Set-Cookie header of an
// HTTP response or the Cookie header of an HTTP request.
// See https://tools.ietf.org/html/rfc6265 for details.
export struct Cookie {
    export name: string,
    export value: string,
    export quoted: boolean,
    export path: string,
    export domain: string,
    export expires: time::Time,
    export raw_expires: string,
    export max_age: integer,
    export secure: boolean,
    export http_only: boolean,
    export same_site: SameSite,
    export partitioned: boolean,
    export raw: string,
    export unparsed: [string],
}

// SameSite allows a server to define a cookie attribute making it impossible for
// the browser to send this cookie along with cross-site requests. The main
// goal is to mitigate the risk of cross-origin information leakage, and provide
// some protection against cross-site request forgery attacks.
// See https://tools.ietf.org/html/draft-ietf-httpbis-cookie-same-site-00 for details.
export type SameSite = integer

export const SAME_SITE_DEFAULT_MODE: SameSite = 1

export const SAME_SITE_LAX_MODE: SameSite = 2

export const SAME_SITE_STRICT_MODE: SameSite = 3

export const SAME_SITE_NONE_MODE: SameSite = 4

let err_blank_cookie = errors::new("http: blank cookie")

let err_equal_not_found_in_cookie = errors::new("http: '=' not found in cookie")

let err_invalid_cookie_name = errors::new("http: invalid cookie name")

let err_invalid_cookie_value = errors::new("http: invalid cookie value")

let err_cookie_num_limit_exceeded = errors::new("http: number of cookies exceeded limit")

const DEFAULT_COOKIE_MAX_NUM = 3000

function cookie_num_within_max(cookie_num: integer) -> boolean {
    let within_default_max = cookie_num <= DEFAULT_COOKIE_MAX_NUM
    if httpcookiemaxnum.value() == "" {
        return within_default_max
    }
    {
        let (custom_max, err) = strconv::atoi(httpcookiemaxnum.value())
        if err == nil {
            let within_custom_max = custom_max == 0 or cookie_num <= custom_max
            if within_default_max != within_custom_max {
                httpcookiemaxnum.inc_non_default()
            }
            return within_custom_max
        }
    }
    return within_default_max
}

// parse_cookie parses a Cookie header value and returns all the cookies
// which were set in it. Since the same cookie name can appear multiple times
// the returned Values can contain more than one value for a given key.
export function parse_cookie(line: string) -> ([&Cookie], Error) {
    let nparts = strings::count(line, ";") + 1
    if not cookie_num_within_max(nparts) {
        return (nil, err_cookie_num_limit_exceeded)
    } else if nparts == 1 and textproto::trim_string(line) == "" {
        return (nil, err_blank_cookie)
    }
    let mutable cookies = ([&Cookie])::with_capacity(nparts)
    for s in strings::split_seq(line, ";") {
        s = textproto::trim_string(s)
        let (name, mutable value, mutable found) = strings::cut(s, "=")
        if not found {
            return (nil, err_equal_not_found_in_cookie)
        }
        if not is_token(name) {
            return (nil, err_invalid_cookie_name)
        }
        let (_re_0_0, quoted, _re_1_2) = parse_cookie_value(value, true)
        value = _re_0_0
        found = _re_1_2
        if not found {
            return (nil, err_invalid_cookie_value)
        }
        cookies = cookies.appending(&Cookie { name: name, value: value, quoted: quoted })
    }
    return (cookies, nil)
}

// parse_set_cookie parses a Set-Cookie header value and returns a cookie.
// It returns an error on syntax error.
export function parse_set_cookie(line: string) -> (&Cookie, Error) {
    let mutable parts = strings::split(textproto::trim_string(line), ";")
    if parts.length() == 1 and parts[0] == "" {
        return (nil, err_blank_cookie)
    }
    parts[0] = textproto::trim_string(parts[0])
    let (mutable name, mutable value, mutable ok) = strings::cut(parts[0], "=")
    if not ok {
        return (nil, err_equal_not_found_in_cookie)
    }
    name = textproto::trim_string(name)
    if not is_token(name) {
        return (nil, err_invalid_cookie_name)
    }
    let (_re_2_0, quoted, _re_3_2) = parse_cookie_value(value, true)
    value = _re_2_0
    ok = _re_3_2
    if not ok {
        return (nil, err_invalid_cookie_value)
    }
    let mutable c = &Cookie { name: name, value: value, quoted: quoted, raw: line }
    {
        let mutable i = 1
        while i < parts.length() {
            parts[i] = textproto::trim_string(parts[i])
            if parts[i].length() == 0 {
                i += 1
                continue
            }
            let (attr, mutable val, _) = strings::cut(parts[i], "=")
            let (lower_attr, is_ascii) = ascii::to_lower(attr)
            if not is_ascii {
                i += 1
                continue
            }
            (val, _, ok) = parse_cookie_value(val, false)
            if not ok {
                c.unparsed = c.unparsed.appending(parts[i])
                i += 1
                continue
            }
            when lower_attr is {
                "samesite" => {
                    let (lower_val, ascii) = ascii::to_lower(val)
                    if not ascii {
                        c.same_site = SAME_SITE_DEFAULT_MODE
                        i += 1
                        continue
                    }
                    when lower_val is {
                        "lax" => {
                            c.same_site = SAME_SITE_LAX_MODE
                        }
                        "strict" => {
                            c.same_site = SAME_SITE_STRICT_MODE
                        }
                        "none" => {
                            c.same_site = SAME_SITE_NONE_MODE
                        }
                        _ => {
                            c.same_site = SAME_SITE_DEFAULT_MODE
                        }
                    }
                    i += 1
                    continue
                }
                "secure" => {
                    c.secure = true
                    i += 1
                    continue
                }
                "httponly" => {
                    c.http_only = true
                    i += 1
                    continue
                }
                "domain" => {
                    c.domain = val
                    i += 1
                    continue
                }
                "max-age" => {
                    let (mutable secs, err) = strconv::atoi(val)
                    if err != nil or (secs != 0 and val[0] == '0') {
                        break
                    }
                    if secs <= 0 {
                        secs = -1
                    }
                    c.max_age = secs
                    i += 1
                    continue
                }
                "expires" => {
                    c.raw_expires = val
                    let (mutable exptime, mutable err) = time::parse(time::RFC1123, val)
                    if err != nil {
                        (exptime, err) = time::parse("Mon, 02-Jan-2006 15:04:05 MST", val)
                        if err != nil {
                            c.expires = time::Time {}
                            break
                        }
                    }
                    c.expires = exptime.utc()
                    i += 1
                    continue
                }
                "path" => {
                    c.path = val
                    i += 1
                    continue
                }
                "partitioned" => {
                    c.partitioned = true
                    i += 1
                    continue
                }
            }
            c.unparsed = c.unparsed.appending(parts[i])
            i += 1
        }
    }
    return (c, nil)
}

// read_set_cookies parses all "Set-Cookie" values from
// the header h and returns the successfully parsed Cookies.
// If the amount of cookies exceeds CookieNumLimit, and httpcookielimitnum
// GODEBUG option is not explicitly turned off, this function will silently
// fail and return an empty slice.
function read_set_cookies(h: Header) -> [&Cookie] {
    let cookie_count = h["Set-Cookie"].length()
    if cookie_count == 0 {
        return ([&Cookie])::with_length(0)
    }
    if not cookie_num_within_max(cookie_count) {
        return ([&Cookie])::with_length(0)
    }
    let mutable cookies = ([&Cookie])::with_capacity(cookie_count)
    for line in h["Set-Cookie"] {
        {
            let (cookie, err) = parse_set_cookie(line)
            if err == nil {
                cookies = cookies.appending(cookie)
            }
        }
    }
    return cookies
}

// set_cookie adds a Set-Cookie header to the provided `ResponseWriter`'s headers.
// The provided cookie must have a valid Name. Invalid cookies may be
// silently dropped.
export function set_cookie(w: ResponseWriter, mutable cookie: &Cookie) {
    {
        let v = cookie.string()
        if v != "" {
            w.header().add("Set-Cookie", v)
        }
    }
}

// Cookie.string returns the serialization of the cookie for use in a `Cookie`
// header (if only Name and Value are set) or a Set-Cookie response
// header (if other fields are set).
// If c is nil or c.Name is invalid, the empty string is returned.
export function (c: &Cookie).string() -> string {
    if c == nil or not is_token(c.name) {
        return ""
    }
    // EXTRA_COOKIE_LENGTH derived from typical length of cookie attributes
    // see RFC 6265 Sec 4.1.
    const EXTRA_COOKIE_LENGTH = 110
    let mutable b = strings::Builder {}
    b.grow(c.name.length() + c.value.length() + c.domain.length() + c.path.length() + EXTRA_COOKIE_LENGTH)
    b.write_string(c.name)
    b.write_rune('=')
    b.write_string(sanitize_cookie_value(c.value, c.quoted))
    if c.path.length() > 0 {
        b.write_string("; Path=")
        b.write_string(sanitize_cookie_path(c.path))
    }
    if c.domain.length() > 0 {
        if valid_cookie_domain(c.domain) {
            let mutable d = c.domain
            if d[0] == '.' {
                d = d[1..]
            }
            b.write_string("; Domain=")
            b.write_string(d)
        } else {
            log::printf("net/http: invalid Cookie.Domain %q; dropping domain attribute", c.domain)
        }
    }
    let buf: [byte; TIME_FORMAT.length()] = ([byte; 29])::zero()
    if valid_cookie_expires(c.expires) {
        b.write_string("; Expires=")
        b.write(c.expires.utc().append_format(buf[..<0], TIME_FORMAT))
    }
    if c.max_age > 0 {
        b.write_string("; Max-Age=")
        b.write(strconv::append_int(buf[..<0], c.max_age as int64, 10))
    } else if c.max_age < 0 {
        b.write_string("; Max-Age=0")
    }
    if c.http_only {
        b.write_string("; HttpOnly")
    }
    if c.secure {
        b.write_string("; Secure")
    }
    when c.same_site is {
        SAME_SITE_DEFAULT_MODE => {
        }
        SAME_SITE_NONE_MODE => {
            b.write_string("; SameSite=None")
        }
        SAME_SITE_LAX_MODE => {
            b.write_string("; SameSite=Lax")
        }
        SAME_SITE_STRICT_MODE => {
            b.write_string("; SameSite=Strict")
        }
    }
    if c.partitioned {
        b.write_string("; Partitioned")
    }
    return b.string()
}

// Cookie.valid reports whether the cookie is valid.
export function (c: &Cookie).valid() -> Error {
    if c == nil {
        return errors::new("http: nil Cookie")
    }
    if not is_token(c.name) {
        return errors::new("http: invalid Cookie.Name")
    }
    if not c.expires.is_zero() and not valid_cookie_expires(c.expires) {
        return errors::new("http: invalid Cookie.Expires")
    }
    {
        let mutable i = 0
        while i < c.value.length() {
            if not valid_cookie_value_byte(c.value[i]) {
                return fmt::errorf("http: invalid byte %q in Cookie.Value", c.value[i])
            }
            i += 1
        }
    }
    if c.path.length() > 0 {
        {
            let mutable i = 0
            while i < c.path.length() {
                if not valid_cookie_path_byte(c.path[i]) {
                    return fmt::errorf("http: invalid byte %q in Cookie.Path", c.path[i])
                }
                i += 1
            }
        }
    }
    if c.domain.length() > 0 {
        if not valid_cookie_domain(c.domain) {
            return errors::new("http: invalid Cookie.Domain")
        }
    }
    if c.partitioned {
        if not c.secure {
            return errors::new("http: partitioned cookies must be set with Secure")
        }
    }
    return nil
}

// read_cookies parses all "Cookie" values from the header h and
// returns the successfully parsed Cookies.
// If filter isn't empty, only cookies of that name are returned.
// If the amount of cookies exceeds CookieNumLimit, and httpcookielimitnum
// GODEBUG option is not explicitly turned off, this function will silently
// fail and return an empty slice.
function read_cookies(h: Header, filter: string) -> [&Cookie] {
    let lines = h["Cookie"]
    if lines.length() == 0 {
        return ([&Cookie])::with_length(0)
    }
    let mutable cookie_count = 0
    for line in lines {
        cookie_count += strings::count(line, ";") + 1
    }
    if not cookie_num_within_max(cookie_count) {
        return ([&Cookie])::with_length(0)
    }
    let mutable cookies = ([&Cookie])::with_capacity(lines.length() + strings::count(lines[0], ";"))
    for line in lines {
        line = textproto::trim_string(line)
        let mutable part: string = ""
        while line.length() > 0 {
            (part, line, _) = strings::cut(line, ";")
            part = textproto::trim_string(part)
            if part == "" {
                continue
            }
            let (mutable name, mutable val, _) = strings::cut(part, "=")
            name = textproto::trim_string(name)
            if not is_token(name) {
                continue
            }
            if filter != "" and filter != name {
                continue
            }
            let (_re_4_0, quoted, ok) = parse_cookie_value(val, true)
            val = _re_4_0
            if not ok {
                continue
            }
            cookies = cookies.appending(&Cookie { name: name, value: val, quoted: quoted })
        }
    }
    return cookies
}

// valid_cookie_domain reports whether v is a valid cookie domain-value.
function valid_cookie_domain(v: string) -> boolean {
    if is_cookie_domain_name(v) {
        return true
    }
    if net::parse_ip(v) != nil and not strings::contains(v, ":") {
        return true
    }
    return false
}

// valid_cookie_expires reports whether v is a valid cookie expires-value.
function valid_cookie_expires(t: time::Time) -> boolean {
    return t.year() >= 1601
}

// is_cookie_domain_name reports whether s is a valid domain name or a valid
// domain name with a leading dot '.'.  It is almost a direct copy of
// package net's isDomainName.
function is_cookie_domain_name(mutable s: string) -> boolean {
    if s.length() == 0 {
        return false
    }
    if s.length() > 255 {
        return false
    }
    if s[0] == '.' {
        s = s[1..]
    }
    let mutable last = '.' as byte
    let mutable ok = false
    let mutable partlen = 0
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            when {
                ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') => {
                    ok = true
                    partlen += 1
                }
                '0' <= c and c <= '9' => {
                    partlen += 1
                }
                c == '-' => {
                    if last == '.' {
                        return false
                    }
                    partlen += 1
                }
                c == '.' => {
                    if last == '.' or last == '-' {
                        return false
                    }
                    if partlen > 63 or partlen == 0 {
                        return false
                    }
                    partlen = 0
                }
                _ => {
                    return false
                }
            }
            last = c
            i += 1
        }
    }
    if last == '-' or partlen > 63 {
        return false
    }
    return ok
}

let mutable cookie_name_sanitizer = strings::new_replacer("\n", "-", "\r", "-")

function sanitize_cookie_name(n: string) -> string {
    return cookie_name_sanitizer.replace(n)
}

// sanitize_cookie_value produces a suitable cookie-value from v.
// It receives a quoted bool indicating whether the value was originally
// quoted.
// https://tools.ietf.org/html/rfc6265#section-4.1.1
// cookie-value      = *cookie-octet / ( DQUOTE *cookie-octet DQUOTE )
// cookie-octet      = %x21 / %x23-2B / %x2D-3A / %x3C-5B / %x5D-7E
// ; US-ASCII characters excluding CTLs,
// ; whitespace DQUOTE, comma, semicolon,
// ; and backslash
// We loosen this as spaces and commas are common in cookie values
// thus we produce a quoted cookie-value if v contains commas or spaces.
// See https://golang.org/issue/7243 for the discussion.
function sanitize_cookie_value(mutable v: string, quoted: boolean) -> string {
    v = sanitize_or_warn("Cookie.Value", valid_cookie_value_byte, v)
    if strings::contains_any(v, " ,") or quoted {
        return "\"" + v + "\""
    }
    return v
}

function valid_cookie_value_byte(b: byte) -> boolean {
    return 0x20 <= b and b < 0x7f and b != '"' and b != ';' and b != '\\'
}

// path-av           = "Path=" path-value
// path-value        = <any CHAR except CTLs or ";">
function sanitize_cookie_path(v: string) -> string {
    return sanitize_or_warn("Cookie.Path", valid_cookie_path_byte, v)
}

function valid_cookie_path_byte(b: byte) -> boolean {
    return 0x20 <= b and b < 0x7f and b != ';'
}

function sanitize_or_warn(field_name: string, valid: (byte) -> boolean, v: string) -> string {
    let mutable ok = true
    {
        let mutable i = 0
        while i < v.length() {
            if valid(v[i]) {
                i += 1
                continue
            }
            log::printf("net/http: invalid byte %q in %s; dropping invalid bytes", v[i], field_name)
            ok = false
            break
            i += 1
        }
    }
    if ok {
        return v
    }
    let mutable buf = ([byte])::with_capacity(v.length())
    {
        let mutable i = 0
        while i < v.length() {
            {
                let b = v[i]
                if valid(b) {
                    buf = buf.appending(b)
                }
            }
            i += 1
        }
    }
    return buf as string
}

// parse_cookie_value parses a cookie value according to RFC 6265.
// If allowDoubleQuote is true, parseCookieValue will consider that it
// is parsing the cookie-value;
// otherwise, it will consider that it is parsing a cookie-av value
// (cookie attribute-value).
// It returns the parsed cookie value, a boolean indicating whether the
// parsing was successful, and a boolean indicating whether the parsed
// value was enclosed in double quotes.
function parse_cookie_value(mutable raw: string, allow_double_quote: boolean) -> (string, boolean, boolean) {
    let mutable quoted: boolean = false
    if allow_double_quote and raw.length() > 1 and raw[0] == '"' and raw[raw.length() - 1] == '"' {
        raw = raw[1..<raw.length() - 1]
        quoted = true
    }
    {
        let mutable i = 0
        while i < raw.length() {
            if not valid_cookie_value_byte(raw[i]) {
                return ("", quoted, false)
            }
            i += 1
        }
    }
    return (raw, quoted, true)
}
