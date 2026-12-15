// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:generate go run gen_encoding_table.go
// Package url parses URLs and implements query escaping.
//
// See RFC 3986. This package generally follows RFC 3986, except where
// it deviates for compatibility reasons.
// RFC 6874 followed for IPv6 zone literals.

// X 0.0.3 — src/net/url/url.x
module url

import bytes
import errors
import fmt
import internal.godebug
import net.netip
import path
import slices
import strconv
import strings
import unsafe as _

let mutable urlstrictcolons = godebug::new("urlstrictcolons")

// ErrorValue reports an error and the operation and URL that caused it.
export struct ErrorValue {
    export op: string,
    export url: string,
    export err: Error,
}

export function (e: &ErrorValue).unwrap() -> Error {
    return e.err
}

export function (e: &ErrorValue).error() -> string {
    return fmt::sprintf("%s %q: %s", e.op, e.url, e.err)
}

export function (e: &ErrorValue).timeout() -> boolean {
    let (t, ok) = try_as<interface { function timeout() -> boolean }>(e.err)
    return ok and t.timeout()
}

export function (e: &ErrorValue).temporary() -> boolean {
    let (t, ok) = try_as<interface { function temporary() -> boolean }>(e.err)
    return ok and t.temporary()
}

const UPPERHEX = "0123456789ABCDEF"

function ishex(c: byte) -> boolean {
    return table[c] & HEX_CHAR != 0
}

// Precondition: ishex(c) is true.
function unhex(c: byte) -> byte {
    return 9 * (c >> 6) + (c & 15)
}

export type EscapeError = string

export function (e: EscapeError).error() -> string {
    return "invalid URL escape " + strconv::quote(e as string)
}

export type InvalidHostError = string

export function (e: InvalidHostError).error() -> string {
    return "invalid character " + strconv::quote(e as string) + " in host name"
}

//x:linkname should_escape net/url.shouldEscape
// See the reference implementation in gen_encoding_table.go.
function should_escape(c: byte, mode: Encoding) -> boolean {
    return table[c] & mode == 0
}

//x:linkname query_unescape net/url.QueryUnescape
// query_unescape does the inverse transformation of `query_escape`,
// converting each 3-byte encoded substring of the form "%AB" into the
// hex-decoded byte 0xAB.
// It returns an error if any % is not followed by two hexadecimal
// digits.
export function query_unescape(s: string) -> (string, Error) {
    return unescape(s, ENCODE_QUERY_COMPONENT)
}

//x:linkname path_unescape net/url.PathUnescape
// path_unescape does the inverse transformation of `path_escape`,
// converting each 3-byte encoded substring of the form "%AB" into the
// hex-decoded byte 0xAB. It returns an error if any % is not followed
// by two hexadecimal digits.
// PathUnescape is identical to `query_unescape` except that it does not
// unescape '+' to ' ' (space).
export function path_unescape(s: string) -> (string, Error) {
    return unescape(s, ENCODE_PATH_SEGMENT)
}

// unescape unescapes a string; the mode specifies
// which section of the URL string is being unescaped.
function unescape(mutable s: string, mode: Encoding) -> (string, Error) {
    let mutable n = 0
    let mutable has_plus = false
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '%' => {
                    n += 1
                    if i + 2 >= s.length() or not ishex(s[i + 1]) or not ishex(s[i + 2]) {
                        s = s[i..]
                        if s.length() > 3 {
                            s = s[..<3]
                        }
                        return ("", s as EscapeError)
                    }
                    if mode == ENCODE_HOST and unhex(s[i + 1]) < 8 and s[i..<i + 3] != "%25" {
                        return ("", s[i..<i + 3] as EscapeError)
                    }
                    if mode == ENCODE_ZONE {
                        let v = (unhex(s[i + 1]) << 4) | unhex(s[i + 2])
                        if s[i..<i + 3] != "%25" and v != ' ' and should_escape(v, ENCODE_HOST) {
                            return ("", s[i..<i + 3] as EscapeError)
                        }
                    }
                    i += 3
                }
                '+' => {
                    has_plus = mode == ENCODE_QUERY_COMPONENT
                    i += 1
                }
                _ => {
                    if (mode == ENCODE_HOST or mode == ENCODE_ZONE) and s[i] < 0x80 and should_escape(s[i], mode) {
                        return ("", s[i..<i + 1] as InvalidHostError)
                    }
                    i += 1
                }
            }
        }
    }
    if n == 0 and not has_plus {
        return (s, nil)
    }
    let mutable unescaped_plus_sign: byte = 0
    when mode is {
        ENCODE_QUERY_COMPONENT => {
            unescaped_plus_sign = ' '
        }
        _ => {
            unescaped_plus_sign = '+'
        }
    }
    let mutable t = strings::Builder {}
    t.grow(s.length() - 2 * n)
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '%' => {
                    t.write_byte((unhex(s[i + 1]) << 4) | unhex(s[i + 2]))
                    i += 2
                }
                '+' => {
                    t.write_byte(unescaped_plus_sign)
                }
                _ => {
                    t.write_byte(s[i])
                }
            }
            i += 1
        }
    }
    return (t.string(), nil)
}

//x:linkname query_escape net/url.QueryEscape
// query_escape escapes the string so it can be safely placed
// inside a `URL` query.
export function query_escape(s: string) -> string {
    return escape(s, ENCODE_QUERY_COMPONENT)
}

//x:linkname path_escape net/url.PathEscape
// path_escape escapes the string so it can be safely placed inside a `URL` path segment,
// replacing special characters (including /) with %XX sequences as needed.
export function path_escape(s: string) -> string {
    return escape(s, ENCODE_PATH_SEGMENT)
}

function escape(s: string, mode: Encoding) -> string {
    let mutable space_count = 0
    let mutable hex_count = 0
    for c in s as [byte] {
        if should_escape(c, mode) {
            if c == ' ' and mode == ENCODE_QUERY_COMPONENT {
                space_count += 1
            } else {
                hex_count += 1
            }
        }
    }
    if space_count == 0 and hex_count == 0 {
        return s
    }
    let buf: [byte; 64] = ([byte; 64])::zero()
    let mutable t: [byte] = nil
    let required = s.length() + 2 * hex_count
    if required <= buf.length() {
        t = buf[..<required]
    } else {
        t = ([byte])::with_length(required)
    }
    if hex_count == 0 {
        t.copy_from(s)
        {
            let mutable i = 0
            while i < s.length() {
                if s[i] == ' ' {
                    t[i] = '+'
                }
                i += 1
            }
        }
        return t as string
    }
    let mutable j = 0
    for c in s as [byte] {
        when {
            c == ' ' and mode == ENCODE_QUERY_COMPONENT => {
                t[j] = '+'
                j += 1
            }
            should_escape(c, mode) => {
                t[j] = '%'
                t[j + 1] = UPPERHEX[c >> 4]
                t[j + 2] = UPPERHEX[c & 15]
                j += 3
            }
            _ => {
                t[j] = c
                j += 1
            }
        }
    }
    return t as string
}

// A URL represents a parsed URL (technically, a URI reference).
// The general form represented is:
// [scheme:][//[userinfo@]host][/]path[?query][#fragment]
// URLs that do not start with a slash after the scheme are interpreted as:
// scheme:opaque[?query][#fragment]
// The Host field contains the host and port subcomponents of the URL.
// When the port is present, it is separated from the host with a colon.
// When the host is an IPv6 address, it must be enclosed in square brackets:
// "[fe80::1]:80". The [net.JoinHostPort] function combines a host and port
// into a string suitable for the Host field, adding square brackets to
// the host when necessary.
// Note that the Path field is stored in decoded form: /%47%6f%2f becomes /Go/.
// A consequence is that it is impossible to tell which slashes in the Path were
// slashes in the raw URL and which were %2f. This distinction is rarely important,
// but when it is, the code should use the `URL.escaped_path` method, which preserves
// the original encoding of Path. The Fragment field is also stored in decoded form,
// use `URL.escaped_fragment` to retrieve the original encoding.
// The `URL.string` method uses the `URL.escaped_path` method to obtain the path.
export struct URL {
    export scheme: string,
    export opaque: string,
    export user: &Userinfo,
    export host: string,
    export path: string,
    export fragment: string,
    export raw_query: string,
    export raw_path: string,
    export raw_fragment: string,
    export force_query: boolean,
    export omit_host: boolean,
}

//x:linkname user net/url.User
// user returns a `Userinfo` containing the provided username
// and no password set.
export function user(username: string) -> &Userinfo {
    return &Userinfo { username_field: username, password_field: "", password_set: false }
}

//x:linkname user_password net/url.UserPassword
// user_password returns a `Userinfo` containing the provided username
// and password.
// This functionality should only be used with legacy web sites.
// RFC 2396 warns that interpreting Userinfo this way
// “is NOT RECOMMENDED, because the passing of authentication
// information in clear text (such as URI) has proven to be a
// security risk in almost every case where it has been used.”
export function user_password(username: string, password: string) -> &Userinfo {
    return &Userinfo { username_field: username, password_field: password, password_set: true }
}

// The Userinfo type is an immutable encapsulation of username and
// password details for a `URL`. An existing Userinfo value is guaranteed
// to have a username set (potentially empty, as allowed by RFC 2396),
// and optionally a password.
export struct Userinfo {
    username_field: string,
    password_field: string,
    password_set: boolean,
}

// Userinfo.username returns the username.
export function (u: &Userinfo).username() -> string {
    if u == nil {
        return ""
    }
    return u.username_field
}

// Userinfo.password returns the password in case it is set, and whether it is set.
export function (u: &Userinfo).password() -> (string, boolean) {
    if u == nil {
        return ("", false)
    }
    return (u.password_field, u.password_set)
}

// Userinfo.string returns the encoded userinfo information in the standard form
// of "username[:password]".
export function (u: &Userinfo).string() -> string {
    if u == nil {
        return ""
    }
    let mutable s = escape(u.username_field, ENCODE_USER_PASSWORD)
    if u.password_set {
        s += ":" + escape(u.password_field, ENCODE_USER_PASSWORD)
    }
    return s
}

//x:linkname get_scheme net/url.getScheme
// Maybe rawURL is of the form scheme:path.
// (Scheme must be [a-zA-Z][a-zA-Z0-9+.-]*)
// If so, return scheme, path; else return "", rawURL.
function get_scheme(raw_url: string) -> (string, string, Error) {
    {
        let mutable i = 0
        while i < raw_url.length() {
            let c = raw_url[i]
            when {
                ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') => {
                }
                ('0' <= c and c <= '9') or c == '+' or c == '-' or c == '.' => {
                    if i == 0 {
                        return ("", raw_url, nil)
                    }
                }
                c == ':' => {
                    if i == 0 {
                        return ("", "", errors::new("missing protocol scheme"))
                    }
                    return (raw_url[..<i], raw_url[i + 1..], nil)
                }
                _ => {
                    return ("", raw_url, nil)
                }
            }
            i += 1
        }
    }
    return ("", raw_url, nil)
}

//x:linkname parse net/url.Parse
// parse parses a raw url into a `URL` structure.
// The url may be relative (a path, without a host) or absolute
// (starting with a scheme). Trying to parse a hostname and path
// without a scheme is invalid but may not necessarily return an
// error, due to parsing ambiguities.
export function parse(raw_url: string) -> (&URL, Error) {
    let (u, frag, _) = strings::cut(raw_url, "#")
    let (mutable url, mutable err) = parse_inner(u, false)
    if err != nil {
        return (nil, &ErrorValue { op: "parse", url: u, err: err })
    }
    if frag == "" {
        return (url, nil)
    }
    {
        err = url.set_fragment(frag)
        if err != nil {
            return (nil, &ErrorValue { op: "parse", url: raw_url, err: err })
        }
    }
    return (url, nil)
}

//x:linkname parse_request_uri net/url.ParseRequestURI
// parse_request_uri parses a raw url into a `URL` structure. It assumes that
// url was received in an HTTP request, so the url is interpreted
// only as an absolute URI or an absolute path.
// The string url is assumed not to have a #fragment suffix.
// (Web browsers strip #fragment before sending the URL to a web server.)
export function parse_request_uri(raw_url: string) -> (&URL, Error) {
    let (url, err) = parse_inner(raw_url, true)
    if err != nil {
        return (nil, &ErrorValue { op: "parse", url: raw_url, err: err })
    }
    return (url, nil)
}

//x:linkname parse_inner net/url.parse
// parse_inner parses a URL from a string in one of two contexts. If
// viaRequest is true, the URL is assumed to have arrived via an HTTP request,
// in which case only absolute URLs or path-absolute relative URLs are allowed.
// If viaRequest is false, all forms of relative URLs are allowed.
function parse_inner(raw_url: string, via_request: boolean) -> (&URL, Error) {
    let mutable rest: string = ""
    let mutable err: Error = nil
    if string_contains_ctl_byte(raw_url) {
        return (nil, errors::new("net/url: invalid control character in URL"))
    }
    if raw_url == "" and via_request {
        return (nil, errors::new("empty url"))
    }
    let mutable url = &URL {}
    if raw_url == "*" {
        url.path = "*"
        return (url, nil)
    }
    {
        (url.scheme, rest, err) = get_scheme(raw_url)
        if err != nil {
            return (nil, err)
        }
    }
    url.scheme = strings::to_lower(url.scheme)
    if strings::has_suffix(rest, "?") and strings::count(rest, "?") == 1 {
        url.force_query = true
        rest = rest[..<rest.length() - 1]
    } else {
        (rest, url.raw_query, _) = strings::cut(rest, "?")
    }
    if not strings::has_prefix(rest, "/") {
        if url.scheme != "" {
            url.opaque = rest
            return (url, nil)
        }
        if via_request {
            return (nil, errors::new("invalid URI for request"))
        }
        {
            let (segment, _, _) = strings::cut(rest, "/")
            if strings::contains(segment, ":") {
                return (nil, errors::new("first path segment in URL cannot contain colon"))
            }
        }
    }
    if (url.scheme != "" or (not via_request and not strings::has_prefix(rest, "///"))) and strings::has_prefix(rest, "//") {
        let mutable authority: string = ""
        (authority, rest) = (rest[2..], "")
        {
            let i = strings::index(authority, "/")
            if i >= 0 {
                (authority, rest) = (authority[..<i], authority[i..])
            }
        }
        (url.user, url.host, err) = parse_authority(url.scheme, authority)
        if err != nil {
            return (nil, err)
        }
    } else if url.scheme != "" and strings::has_prefix(rest, "/") {
        url.omit_host = true
    }
    {
        let err = url.set_path(rest)
        if err != nil {
            return (nil, err)
        }
    }
    return (url, nil)
}

//x:linkname parse_authority net/url.parseAuthority
function parse_authority(scheme: string, authority: string) -> (&Userinfo, string, Error) {
    let mutable user_1: &Userinfo = nil
    let mutable host: string = ""
    let mutable err: Error = nil
    let i = strings::last_index(authority, "@")
    if i < 0 {
        (host, err) = parse_host(scheme, authority)
    } else {
        (host, err) = parse_host(scheme, authority[i + 1..])
    }
    if err != nil {
        return (nil, "", err)
    }
    if i < 0 {
        return (nil, host, nil)
    }
    let mutable userinfo = authority[..<i]
    if not valid_userinfo(userinfo) {
        return (nil, "", errors::new("net/url: invalid userinfo"))
    }
    if not strings::contains(userinfo, ":") {
        {
            (userinfo, err) = unescape(userinfo, ENCODE_USER_PASSWORD)
            if err != nil {
                return (nil, "", err)
            }
        }
        user_1 = user(userinfo)
    } else {
        let (mutable username, mutable password, _) = strings::cut(userinfo, ":")
        {
            (username, err) = unescape(username, ENCODE_USER_PASSWORD)
            if err != nil {
                return (nil, "", err)
            }
        }
        {
            (password, err) = unescape(password, ENCODE_USER_PASSWORD)
            if err != nil {
                return (nil, "", err)
            }
        }
        user_1 = user_password(username, password)
    }
    return (user_1, host, nil)
}

//x:linkname parse_host net/url.parseHost
// parse_host parses host as an authority without user
// information. That is, as host[:port].
function parse_host(scheme: string, mutable host: string) -> (string, Error) {
    {
        let open_bracket_idx = strings::last_index(host, "[")
        if open_bracket_idx > 0 {
            return ("", errors::new("invalid IP-literal"))
        } else if open_bracket_idx == 0 {
            let close_bracket_idx = strings::last_index(host, "]")
            if close_bracket_idx < 0 {
                return ("", errors::new("missing ']' in host"))
            }
            let colon_port = host[close_bracket_idx + 1..]
            if not valid_optional_port(colon_port) {
                return ("", fmt::errorf("invalid port %q after host", colon_port))
            }
            let (unescaped_colon_port, mutable err) = unescape(colon_port, ENCODE_HOST)
            if err != nil {
                return ("", err)
            }
            let hostname = host[open_bracket_idx + 1..<close_bracket_idx]
            let mutable unescaped_hostname: string = ""
            let zone_idx = strings::index(hostname, "%25")
            if zone_idx >= 0 {
                let (host_part, mutable err) = unescape(hostname[..<zone_idx], ENCODE_HOST)
                if err != nil {
                    return ("", err)
                }
                let (zone_part, _re_0_1) = unescape(hostname[zone_idx..], ENCODE_ZONE)
                err = _re_0_1
                if err != nil {
                    return ("", err)
                }
                unescaped_hostname = host_part + zone_part
            } else {
                let mutable err: Error = nil
                (unescaped_hostname, err) = unescape(hostname, ENCODE_HOST)
                if err != nil {
                    return ("", err)
                }
            }
            let (addr, _re_1_1) = netip::parse_addr(unescaped_hostname)
            err = _re_1_1
            if err != nil {
                return ("", fmt::errorf("invalid host: %w", err))
            }
            if addr.is4() {
                return ("", errors::new("invalid IP-literal"))
            }
            return ("[" + unescaped_hostname + "]" + unescaped_colon_port, nil)
        } else {
            {
                let mutable i = strings::index(host, ":")
                if i != -1 {
                    let last_colon = strings::last_index(host, ":")
                    if last_colon != i {
                        if scheme == "http" or scheme == "https" {
                            if urlstrictcolons.value() == "0" {
                                urlstrictcolons.inc_non_default()
                                i = last_colon
                            }
                        } else {
                            i = last_colon
                        }
                    }
                    let colon_port = host[i..]
                    if not valid_optional_port(colon_port) {
                        return ("", fmt::errorf("invalid port %q after host", colon_port))
                    }
                }
            }
        }
    }
    let mutable err: Error = nil
    {
        (host, err) = unescape(host, ENCODE_HOST)
        if err != nil {
            return ("", err)
        }
    }
    return (host, nil)
}

// URL.set_path sets the Path and RawPath fields of the URL based on the provided
// escaped path p. It maintains the invariant that RawPath is only specified
// when it differs from the default encoding of the path.
// For example:
// - setPath("/foo/bar")   will set Path="/foo/bar" and RawPath=""
// - setPath("/foo%2fbar") will set Path="/foo/bar" and RawPath="/foo%2fbar"
// setPath will return an error only if the provided path contains an invalid
// escaping.
// setPath should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/sagernet/sing
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname bad_set_path net/url.(*URL).setPath
function (mutable u: &URL).set_path(p: string) -> Error {
    let (path, err) = unescape(p, ENCODE_PATH)
    if err != nil {
        return err
    }
    u.path = path
    {
        let escp = escape(path, ENCODE_PATH)
        if p == escp {
            u.raw_path = ""
        } else {
            u.raw_path = p
        }
    }
    return nil
}

// for linkname because we cannot linkname methods directly
extern function bad_set_path(_: &URL, _: string) -> Error

// URL.escaped_path returns the escaped form of u.Path.
// In general there are multiple possible escaped forms of any path.
// EscapedPath returns u.RawPath when it is a valid escaping of u.Path.
// Otherwise EscapedPath ignores u.RawPath and computes an escaped
// form on its own.
// The `URL.string` and `URL.request_uri` methods use EscapedPath to construct
// their results.
// In general, code should call EscapedPath instead of
// reading u.RawPath directly.
export function (u: &URL).escaped_path() -> string {
    if u.raw_path != "" and valid_encoded(u.raw_path, ENCODE_PATH) {
        let (p, err) = unescape(u.raw_path, ENCODE_PATH)
        if err == nil and p == u.path {
            return u.raw_path
        }
    }
    if u.path == "*" {
        return "*"
    }
    return escape(u.path, ENCODE_PATH)
}

//x:linkname valid_encoded net/url.validEncoded
// valid_encoded reports whether s is a valid encoded path or fragment,
// according to mode.
// It must not contain any bytes that require escaping during encoding.
function valid_encoded(s: string, mode: Encoding) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '!' | '$' | '&' | '\'' | '(' | ')' | '*' | '+' | ',' | ';' | '=' | ':' | '@' => {
                }
                '[' | ']' => {
                }
                '%' => {
                }
                _ => {
                    if should_escape(s[i], mode) {
                        return false
                    }
                }
            }
            i += 1
        }
    }
    return true
}

// URL.set_fragment is like setPath but for Fragment/RawFragment.
function (mutable u: &URL).set_fragment(f: string) -> Error {
    let (frag, err) = unescape(f, ENCODE_FRAGMENT)
    if err != nil {
        return err
    }
    u.fragment = frag
    {
        let escf = escape(frag, ENCODE_FRAGMENT)
        if f == escf {
            u.raw_fragment = ""
        } else {
            u.raw_fragment = f
        }
    }
    return nil
}

// URL.escaped_fragment returns the escaped form of u.Fragment.
// In general there are multiple possible escaped forms of any fragment.
// EscapedFragment returns u.RawFragment when it is a valid escaping of u.Fragment.
// Otherwise EscapedFragment ignores u.RawFragment and computes an escaped
// form on its own.
// The `URL.string` method uses EscapedFragment to construct its result.
// In general, code should call EscapedFragment instead of
// reading u.RawFragment directly.
export function (u: &URL).escaped_fragment() -> string {
    if u.raw_fragment != "" and valid_encoded(u.raw_fragment, ENCODE_FRAGMENT) {
        let (f, err) = unescape(u.raw_fragment, ENCODE_FRAGMENT)
        if err == nil and f == u.fragment {
            return u.raw_fragment
        }
    }
    return escape(u.fragment, ENCODE_FRAGMENT)
}

//x:linkname valid_optional_port net/url.validOptionalPort
// valid_optional_port reports whether port is either an empty string
// or matches /^:\d*$/
function valid_optional_port(port: string) -> boolean {
    if port == "" {
        return true
    }
    if port[0] != ':' {
        return false
    }
    for b in port[1..] {
        if b < '0' or b > '9' {
            return false
        }
    }
    return true
}

// URL.string reassembles the `URL` into a valid URL string.
// The general form of the result is one of:
// scheme:opaque?query#fragment
// scheme://userinfo@host/path?query#fragment
// If u.Opaque is non-empty, String uses the first form;
// otherwise it uses the second form.
// Any non-ASCII characters in host are escaped.
// To obtain the path, String uses u.EscapedPath().
// In the second form, the following rules apply:
// - if u.Scheme is empty, scheme: is omitted.
// - if u.User is nil, userinfo@ is omitted.
// - if u.Host is empty, host/ is omitted.
// - if u.Scheme and u.Host are empty and u.User is nil,
// the entire scheme://userinfo@host/ is omitted.
// - if u.Host is non-empty and u.Path begins with a /,
// the form host/path does not add its own /.
// - if u.RawQuery is empty, ?query is omitted.
// - if u.Fragment is empty, #fragment is omitted.
export function (mutable u: &URL).string() -> string {
    let mutable buf = strings::Builder {}
    let mutable n = u.scheme.length()
    if u.opaque != "" {
        n += u.opaque.length()
    } else {
        if not u.omit_host and (u.scheme != "" or u.host != "" or u.user != nil) {
            let username = u.user.username()
            let (password, _) = u.user.password()
            n += username.length() + password.length() + u.host.length()
        }
        n += u.path.length()
    }
    n += u.raw_query.length() + u.raw_fragment.length()
    n += (":" + "//" + "//" + ":" + "@" + "/" + "./" + "?" + "#").length()
    buf.grow(n)
    if u.scheme != "" {
        buf.write_string(u.scheme)
        buf.write_byte(':')
    }
    if u.opaque != "" {
        buf.write_string(u.opaque)
    } else {
        if u.scheme != "" or u.host != "" or u.user != nil {
            if u.omit_host and u.host == "" and u.user == nil {
            } else {
                if u.host != "" or u.path != "" or u.user != nil {
                    buf.write_string("//")
                }
                {
                    let mutable ui = u.user
                    if ui != nil {
                        buf.write_string(ui.string())
                        buf.write_byte('@')
                    }
                }
                {
                    let h = u.host
                    if h != "" {
                        buf.write_string(escape(h, ENCODE_HOST))
                    }
                }
            }
        }
        let mutable path = u.escaped_path()
        if u.omit_host and u.host == "" and u.user == nil and strings::has_prefix(path, "//") {
            buf.write_string("%2F")
            path = path[1..]
        }
        if path != "" and path[0] != '/' and u.host != "" {
            buf.write_byte('/')
        }
        if buf.len() == 0 {
            {
                let (segment, _, _) = strings::cut(path, "/")
                if strings::contains(segment, ":") {
                    buf.write_string("./")
                }
            }
        }
        buf.write_string(path)
    }
    if u.force_query or u.raw_query != "" {
        buf.write_byte('?')
        buf.write_string(u.raw_query)
    }
    if u.fragment != "" {
        buf.write_byte('#')
        buf.write_string(u.escaped_fragment())
    }
    return buf.string()
}

// URL.redacted is like `URL.string` but replaces any password with "xxxxx".
// Only the password in u.User is redacted.
export function (u: &URL).redacted() -> string {
    if u == nil {
        return ""
    }
    let mutable ru = *u
    {
        let (_, has) = ru.user.password()
        if has {
            ru.user = user_password(ru.user.username(), "xxxxx")
        }
    }
    return ru.string()
}

// Values maps a string key to a list of values.
// It is typically used for query parameters and form values.
// Unlike in the http.Header map, the keys in a Values map
// are case-sensitive.
export type Values = {string: [string]}

// Values.get gets the first value associated with the given key.
// If there are no values associated with the key, Get returns
// the empty string. To access multiple values, use the map
// directly.
export function (v: Values).get(key: string) -> string {
    let vs = v[key]
    if vs.length() == 0 {
        return ""
    }
    return vs[0]
}

// Values.set sets the key to value. It replaces any existing
// values.
export function (mutable v: Values).set(key: string, value: string) {
    v[key] = [value]
}

// Values.add adds the value to key. It appends to any existing
// values associated with key.
export function (mutable v: Values).add(key: string, value: string) {
    v[key] = v[key].appending(value)
}

// Values.del deletes the values associated with key.
export function (v: Values).del(key: string) {
    v.remove(key)
}

// Values.has checks whether a given key is set.
export function (v: Values).has(key: string) -> boolean {
    let (_, ok) = v[key]
    return ok
}

// Values.clone creates a deep copy of the subject `Values`.
export function (vs: Values).clone() -> Values {
    if vs == nil {
        return nil
    }
    let mutable new_vals = Values::with_capacity(vs.length())
    for (k, v) in vs {
        new_vals[k] = slices::clone(v)
    }
    return new_vals
}

//x:linkname parse_query net/url.ParseQuery
// parse_query parses the URL-encoded query string and returns
// a map listing the values specified for each key.
// ParseQuery always returns a non-nil map containing all the
// valid query parameters found; err describes the first decoding error
// encountered, if any.
// Query is expected to be a list of key=value settings separated by ampersands.
// A setting without an equals sign is interpreted as a key set to an empty
// value.
// Settings containing a non-URL-encoded semicolon are considered invalid.
export function parse_query(query: string) -> (Values, Error) {
    let m = Values::new()
    let err = parse_query_inner(m, query)
    return (m, err)
}

let mutable urlmaxqueryparams = godebug::new("urlmaxqueryparams")

// Keep this in sync with net/http/httputil.
const DEFAULT_MAX_PARAMS = 10000

//x:linkname url_params_within_max net/url.urlParamsWithinMax
function url_params_within_max(params: integer) -> boolean {
    let within_default_max = params <= DEFAULT_MAX_PARAMS
    if urlmaxqueryparams.value() == "" {
        return within_default_max
    }
    let (custom_max, err) = strconv::atoi(urlmaxqueryparams.value())
    if err != nil {
        return within_default_max
    }
    let within_custom_max = custom_max == 0 or params < custom_max
    if within_default_max != within_custom_max {
        urlmaxqueryparams.inc_non_default()
    }
    return within_custom_max
}

//x:linkname parse_query_inner net/url.parseQuery
function parse_query_inner(mutable m: Values, mutable query: string) -> Error {
    let mutable err: Error = nil
    if not url_params_within_max(strings::count(query, "&") + 1) {
        return errors::new("number of URL query parameters exceeded limit")
    }
    while query != "" {
        let mutable key: string = ""
        (key, query, _) = strings::cut(query, "&")
        if strings::contains(key, ";") {
            err = fmt::errorf("invalid semicolon separator in query")
            continue
        }
        if key == "" {
            continue
        }
        let (_re_2_0, mutable value, _) = strings::cut(key, "=")
        key = _re_2_0
        let (_re_3_0, mutable err1) = query_unescape(key)
        key = _re_3_0
        if err1 != nil {
            if err == nil {
                err = err1
            }
            continue
        }
        (value, err1) = query_unescape(value)
        if err1 != nil {
            if err == nil {
                err = err1
            }
            continue
        }
        m[key] = m[key].appending(value)
    }
    return err
}

// Values.encode encodes the values into “URL encoded” form
// ("bar=baz&foo=quux") sorted by key.
export function (v: Values).encode() -> string {
    if v.length() == 0 {
        return ""
    }
    let mutable buf = strings::Builder {}
    let mutable keys = ([string])::with_length(v.length())
    let mutable i: integer = 0
    for (k, _) in v {
        keys[i] = k
        i += 1
    }
    slices::sort(keys)
    for k in keys {
        let vs = v[k]
        let key_escaped = query_escape(k)
        for v in vs {
            if buf.len() > 0 {
                buf.write_byte('&')
            }
            buf.write_string(key_escaped)
            buf.write_byte('=')
            buf.write_string(query_escape(v))
        }
    }
    return buf.string()
}

//x:linkname resolve_path net/url.resolvePath
// resolve_path applies special path segments from refs and applies
// them to base, per RFC 3986.
function resolve_path(base: string, ref: string) -> string {
    let mutable full: string = ""
    if ref == "" {
        full = base
    } else if ref[0] != '/' {
        let i = strings::last_index(base, "/")
        full = base[..<i + 1] + ref
    } else {
        full = ref
    }
    if full == "" {
        return ""
    }
    let mutable dst = ([byte])::with_capacity(full.length() + 1)
    dst = dst.appending('/')
    let mutable elem = ""
    let mutable remaining = full
    let mutable found = true
    let mutable first = true
    while found {
        (elem, remaining, found) = strings::cut(remaining, "/")
        when elem is {
            "." => {
                first = false
                continue
            }
            ".." => {
                {
                    let i = bytes::last_index_byte(dst[1..], '/')
                    if i >= 0 {
                        dst = dst[..<i + 1]
                    } else {
                        dst = dst[..<1]
                    }
                }
                first = dst.length() == 1
            }
            _ => {
                if not first {
                    dst = dst.appending('/')
                }
                dst = dst.extend(elem)
                first = false
            }
        }
    }
    if elem == "." or elem == ".." {
        dst = dst.appending('/')
    }
    if dst.length() > 1 and dst[1] == '/' {
        return dst[1..] as string
    }
    return dst as string
}

// URL.is_abs reports whether the `URL` is absolute.
// Absolute means that it has a non-empty scheme.
export function (u: &URL).is_abs() -> boolean {
    return u.scheme != ""
}

// URL.parse parses a `URL` in the context of the receiver. The provided URL
// may be relative or absolute. Parse returns nil, err on parse
// failure, otherwise its return value is the same as `URL.resolve_reference`.
export function (mutable u: &URL).parse(ref: string) -> (&URL, Error) {
    let (ref_url, err) = parse(ref)
    if err != nil {
        return (nil, err)
    }
    return (u.resolve_reference(ref_url), nil)
}

// URL.resolve_reference resolves a URI reference to an absolute URI from
// an absolute base URI u, per RFC 3986 Section 5.2. The URI reference
// may be relative or absolute. ResolveReference always returns a new
// `URL` instance, even if the returned URL is identical to either the
// base or reference. If ref is an absolute URL, then ResolveReference
// ignores base and returns a copy of ref.
export function (mutable u: &URL).resolve_reference(mutable ref: &URL) -> &URL {
    let mutable url = *ref
    if ref.scheme == "" {
        url.scheme = u.scheme
    }
    if ref.scheme != "" or ref.host != "" or ref.user != nil {
        url.set_path(resolve_path(ref.escaped_path(), ""))
        return &url
    }
    if ref.opaque != "" {
        url.user = nil
        url.host = ""
        url.path = ""
        return &url
    }
    if ref.path == "" and not ref.force_query and ref.raw_query == "" {
        url.raw_query = u.raw_query
        if ref.fragment == "" {
            url.fragment = u.fragment
            url.raw_fragment = u.raw_fragment
        }
    }
    if ref.path == "" and u.opaque != "" {
        url.opaque = u.opaque
        url.user = nil
        url.host = ""
        url.path = ""
        return &url
    }
    url.host = u.host
    url.user = u.user
    url.set_path(resolve_path(u.escaped_path(), ref.escaped_path()))
    return &url
}

// URL.query parses RawQuery and returns the corresponding values.
// It silently discards malformed value pairs.
// To check errors use `parse_query`.
export function (u: &URL).query() -> Values {
    let (v, _) = parse_query(u.raw_query)
    return v
}

// URL.request_uri returns the encoded path?query or opaque?query
// string that would be used in an HTTP request for u.
export function (mutable u: &URL).request_uri() -> string {
    let mutable result = u.opaque
    if result == "" {
        result = u.escaped_path()
        if result == "" {
            result = "/"
        }
    } else {
        if strings::has_prefix(result, "//") {
            result = u.scheme + ":" + result
        }
    }
    if u.force_query or u.raw_query != "" {
        result += "?" + u.raw_query
    }
    return result
}

// URL.hostname returns u.Host, stripping any valid port number if present.
// If the result is enclosed in square brackets, as literal IPv6 addresses are,
// the square brackets are removed from the result.
export function (u: &URL).hostname() -> string {
    let (host, _) = split_host_port(u.host)
    return host
}

// URL.port returns the port part of u.Host, without the leading colon.
// If u.Host doesn't contain a valid numeric port, Port returns an empty string.
export function (u: &URL).port() -> string {
    let (_, port) = split_host_port(u.host)
    return port
}

//x:linkname split_host_port net/url.splitHostPort
// split_host_port separates host and port. If the port is not valid, it returns
// the entire input as host, and it doesn't check the validity of the host.
// Unlike net.SplitHostPort, but per RFC 3986, it requires ports to be numeric.
function split_host_port(host_port: string) -> (string, string) {
    let mutable host: string = ""
    let mutable port: string = ""
    host = host_port
    let colon = strings::last_index_byte(host, ':')
    if colon != -1 and valid_optional_port(host[colon..]) {
        (host, port) = (host[..<colon], host[colon + 1..])
    }
    if strings::has_prefix(host, "[") and strings::has_suffix(host, "]") {
        host = host[1..<host.length() - 1]
    }
    return (host, port)
}

export function (mutable u: &URL).marshal_binary() -> ([byte], Error) {
    return u.append_binary(nil)
}

export function (mutable u: &URL).append_binary(b: [byte]) -> ([byte], Error) {
    return (b.extend(u.string()), nil)
}

export function (mutable u: &URL).unmarshal_binary(text: [byte]) -> Error {
    let (u1, err) = parse(text as string)
    if err != nil {
        return err
    }
    *u = *u1
    return nil
}

// URL.join_path returns a new `URL` with the provided path elements joined to
// any existing path and the resulting path cleaned of any ./ or ../ elements.
// Any sequences of multiple / characters will be reduced to a single /.
// Path elements must already be in escaped form, as produced by `path_escape`.
export function (mutable u: &URL).join_path(elem: [string]...) -> &URL {
    let (url, _) = u.join_path_inner(elem...)
    return url
}

function (mutable u: &URL).join_path_inner(mutable elem: [string]...) -> (&URL, Error) {
    elem = ([string]) { u.escaped_path() }.extend(elem)
    let mutable p: string = ""
    if not strings::has_prefix(elem[0], "/") {
        elem[0] = "/" + elem[0]
        p = path::join(elem...)[1..]
    } else {
        p = path::join(elem...)
    }
    if strings::has_suffix(elem[elem.length() - 1], "/") and not strings::has_suffix(p, "/") {
        p += "/"
    }
    let mutable url = *u
    let err = url.set_path(p)
    return (&url, err)
}

//x:linkname valid_userinfo net/url.validUserinfo
// valid_userinfo reports whether s is a valid userinfo string per RFC 3986
// Section 3.2.1:
// userinfo    = *( unreserved / pct-encoded / sub-delims / ":" )
// unreserved  = ALPHA / DIGIT / "-" / "." / "_" / "~"
// sub-delims  = "!" / "$" / "&" / "'" / "(" / ")"
// / "*" / "+" / "," / ";" / "="
// It doesn't validate pct-encoded. The caller does that via func unescape.
function valid_userinfo(s: string) -> boolean {
    for r in s {
        if 'A' <= r and r <= 'Z' {
            continue
        }
        if 'a' <= r and r <= 'z' {
            continue
        }
        if '0' <= r and r <= '9' {
            continue
        }
        when r is {
            '-' | '.' | '_' | ':' | '~' | '!' | '$' | '&' | '\'' | '(' | ')' | '*' | '+' | ',' | ';' | '=' | '%' => {
                continue
            }
            '@' => {
                continue
            }
            _ => {
                return false
            }
        }
    }
    return true
}

//x:linkname string_contains_ctl_byte net/url.stringContainsCTLByte
// string_contains_ctl_byte reports whether s contains any ASCII control character.
function string_contains_ctl_byte(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if b < ' ' or b == 0x7f {
                return true
            }
            i += 1
        }
    }
    return false
}

//x:linkname join_path net/url.JoinPath
// join_path returns a `URL` string with the provided path elements joined to
// the existing path of base and the resulting path cleaned of any ./ or ../ elements.
// Path elements must already be in escaped form, as produced by `path_escape`.
export function join_path(base: string, elem: [string]...) -> (string, Error) {
    let result: string = ""
    let mutable err: Error = nil
    let (mutable url, _re_4_1) = parse(base)
    err = _re_4_1
    if err != nil {
        return (result, err)
    }
    let (mutable res, _re_5_1) = url.join_path_inner(elem...)
    err = _re_5_1
    if err != nil {
        return ("", err)
    }
    return (res.string(), nil)
}

// URL.clone creates a deep copy of the fields of the subject `URL`.
export function (u: &URL).clone() -> &URL {
    if u == nil {
        return nil
    }
    let mutable uc = function(v: URL) -> &URL {
        return &v
    }(*u)
    if u.user != nil {
        uc.user = function(v: Userinfo) -> &Userinfo {
            return &v
        }(*u.user)
    }
    return uc
}
