// X standard library: Go net/url compatibility model (module neturl)
//
// Extends the base http.Url record with the remaining net/url.URL state
// (userinfo, opaque part, force-query, omit-host, raw path/fragment) and
// implements RFC 3986 reference parsing and resolution, path/fragment
// escaping, redaction, request-URI formatting and binary marshaling.
// The parser accepts both absolute URLs and relative references, rejects
// malformed percent escapes and control characters, and keeps raw query and
// fragment text so serialization round-trips.

module neturl

import bytes
import errors
import gurlx
import http
import netip
import strings
import utf8

record NeturlUrl {
    scheme: string,
    opaque: string,
    user: Option<GurlUserinfo>,
    host: string,
    port: integer,
    path: string,
    raw_path: string,
    omit_host: boolean,
    force_query: boolean,
    query: string,
    fragment: string,
    raw_fragment: string,
}

function neturl_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function neturl_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    return -1
}

function neturl_hex_char(value: integer, upper: boolean) -> character {
    let mutable code = 48 + value
    if value >= 10 then {
        if upper then {
            code = 65 + value - 10
        } else {
            code = 97 + value - 10
        }
    }
    return code as character
}

function neturl_percent_encode_char(ch: character, upper: boolean) -> string {
    let mutable code = ch as integer
    if code < 0 or code > 1114111 or (code >= 55296 and code <= 57343) then {
        code = 65533
    }
    let raw_bytes = bytes.new()
    if code < 128 then {
        bytes.append(raw_bytes, code)
    } else if code < 2048 then {
        bytes.append(raw_bytes, 192 | ((code >> 6) & 63))
        bytes.append(raw_bytes, 128 | (code & 63))
    } else if code < 65536 then {
        bytes.append(raw_bytes, 224 | ((code >> 12) & 15))
        bytes.append(raw_bytes, 128 | ((code >> 6) & 63))
        bytes.append(raw_bytes, 128 | (code & 63))
    } else {
        bytes.append(raw_bytes, 240 | ((code >> 18) & 7))
        bytes.append(raw_bytes, 128 | ((code >> 12) & 63))
        bytes.append(raw_bytes, 128 | ((code >> 6) & 63))
        bytes.append(raw_bytes, 128 | (code & 63))
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < bytes.length(raw_bytes) {
        let b = _runtime_bytes_get(raw_bytes, i) & 255
        out.append_char('%')
        out.append_char(neturl_hex_char((b >> 4) & 15, upper))
        out.append_char(neturl_hex_char(b & 15, upper))
        i += 1
    }
    return out.to_string()
}

function neturl_host_char_allowed(ch: character) -> boolean {
    let code = ch as integer
    if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) then { return true }
    if code == 33 or code == 34 or code == 36 or code == 38 or code == 39 then { return true }
    if code == 40 or code == 41 or code == 42 or code == 43 or code == 44 or code == 45 then { return true }
    if code == 46 or code == 58 or code == 59 or code == 60 or code == 61 or code == 62 then { return true }
    if code == 91 or code == 93 or code == 95 or code == 126 then { return true }
    return false
}

function neturl_host_code_allowed(code: integer) -> boolean {
    if code < 0 or code > 127 then { return false }
    return neturl_host_char_allowed(code as character)
}

function neturl_path_char_allowed(ch: character) -> boolean {
    let code = ch as integer
    if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) then { return true }
    if code == 45 or code == 95 or code == 46 or code == 126 then { return true }
    if code == 36 or code == 38 or code == 43 or code == 44 or code == 47 then { return true }
    if code == 58 or code == 59 or code == 61 or code == 64 then { return true }
    return false
}

function neturl_fragment_char_allowed(ch: character) -> boolean {
    let code = ch as integer
    if neturl_path_char_allowed(ch) then { return true }
    if code == 33 or code == 40 or code == 41 or code == 42 or code == 63 then { return true }
    return false
}

function neturl_userinfo_char_allowed(ch: character) -> boolean {
    let code = ch as integer
    if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) then { return true }
    if code == 45 or code == 95 or code == 46 or code == 126 then { return true }
    if code == 36 or code == 38 or code == 43 or code == 44 or code == 59 or code == 61 then { return true }
    return false
}

function neturl_valid_userinfo(text: string) -> boolean {
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or
            code == 45 or code == 46 or code == 95 or code == 58 or code == 126 or
            code == 33 or code == 36 or code == 38 or code == 39 or code == 40 or code == 41 or
            code == 42 or code == 43 or code == 44 or code == 59 or code == 61 or
            code == 37 or code == 64
        if not ok then { return false }
        i += 1
    }
    return true
}

// Decodes %XX escapes in a component with mode-specific validation.
// Modes: "path"/"fragment"/"userinfo" (generic), "host", "zone".
function neturl_unescape_with_mode(text: string, mode: string) -> Result<string, Error> {
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code == 37 then {
            if i + 2 >= text.length() then {
                return Result.error(problem: neturl_invalid("net/url: invalid URL escape"))
            }
            let hi = neturl_hex_value(text[i + 1])
            let lo = neturl_hex_value(text[i + 2])
            if hi < 0 or lo < 0 then {
                return Result.error(problem: neturl_invalid("net/url: invalid URL escape"))
            }
            let b = hi * 16 + lo
            if mode == "host" and b < 128 and b != 37 then {
                return Result.error(problem: neturl_invalid("net/url: invalid URL escape"))
            }
            if mode == "zone" and b != 37 and b != 32 and not neturl_host_code_allowed(b) then {
                return Result.error(problem: neturl_invalid("net/url: invalid URL escape"))
            }
            i += 3
        } else {
            if (mode == "host" or mode == "zone") and code < 128 and not neturl_host_char_allowed(ch) then {
                return Result.error(problem: neturl_invalid("net/url: invalid character in host name"))
            }
            i += 1
        }
    }
    let mutable out = new_string_builder()
    i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '%' then {
            let raw_bytes = bytes.new()
            let mutable cursor = i
            while cursor + 2 < text.length() and text[cursor] == '%' and
                neturl_hex_value(text[cursor + 1]) >= 0 and neturl_hex_value(text[cursor + 2]) >= 0 {
                let b = neturl_hex_value(text[cursor + 1]) * 16 + neturl_hex_value(text[cursor + 2])
                bytes.append(raw_bytes, b)
                cursor += 3
            }
            let decoded = utf8.to_valid_string(raw_bytes)
            out.append(decoded)
            i = cursor
        } else {
            out.append_char(ch)
            i += 1
        }
    }
    return Result.ok(value: out.to_string())
}

// Decodes %XX escapes in a component. Unlike query unescaping, '+' stays '+'.
function neturl_unescape_component(text: string) -> Result<string, Error> {
    return neturl_unescape_with_mode(text, "path")
}

function neturl_validate_escapes(text: string) -> Result<unit, Error> {
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code == 37 then {
            if i + 2 >= text.length() then {
                return Result.error(problem: neturl_invalid("net/url: invalid URL escape"))
            }
            if neturl_hex_value(text[i + 1]) < 0 or neturl_hex_value(text[i + 2]) < 0 then {
                return Result.error(problem: neturl_invalid("net/url: invalid URL escape"))
            }
            i += 3
        } else {
            if code < 32 or code == 127 then {
                return Result.error(problem: neturl_invalid("net/url: invalid control character in URL"))
            }
            i += 1
        }
    }
    return Result.ok(value: ())
}

function neturl_mode_allows(mode: string, ch: character) -> boolean {
    if mode == "path" then { return neturl_path_char_allowed(ch) }
    if mode == "fragment" then { return neturl_fragment_char_allowed(ch) }
    if mode == "userinfo" then { return neturl_userinfo_char_allowed(ch) }
    if mode == "host" or mode == "zone" then { return neturl_host_char_allowed(ch) }
    return neturl_path_char_allowed(ch)
}

// Canonical escaping (like Go's escape): every literal '%' is escaped, even
// when followed by hex digits.
function neturl_escape_canonical(text: string, mode: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if neturl_mode_allows(mode, ch) and code >= 33 and code < 127 then {
            out.append_char(ch)
        } else {
            out.append(neturl_percent_encode_char(ch, true))
        }
        i += 1
    }
    return out.to_string()
}

function neturl_escape_host(text: string) -> string {
    return neturl_escape_canonical(text, "host")
}

// Compatibility escaping: preserves already-valid %XX sequences verbatim.
function neturl_escape_with_mode(text: string, mode: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '%' and i + 2 < text.length() and neturl_hex_value(text[i + 1]) >= 0 and neturl_hex_value(text[i + 2]) >= 0 then {
            out.append_char(ch)
            out.append_char(text[i + 1])
            out.append_char(text[i + 2])
            i += 3
            continue
        }
        let code = ch as integer
        let allowed = neturl_mode_allows(mode, ch)
        if allowed and code >= 33 and code < 127 then {
            out.append_char(ch)
        } else {
            out.append(neturl_percent_encode_char(ch, true))
        }
        i += 1
    }
    return out.to_string()
}

function neturl_valid_encoded(text: string, mode: string) -> boolean {
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code >= 128 or code < 33 or code == 127 then { return false }
        if ch == '!' or ch == '$' or ch == '&' or ch == '\'' or ch == '(' or ch == ')' or ch == '*' or
            ch == '+' or ch == ',' or ch == ';' or ch == '=' or ch == ':' or ch == '@' or
            ch == '[' or ch == ']' or ch == '%' then {
            // sub-delims / pchar extras / pct-encoded
        } else if not neturl_mode_allows(mode, ch) then {
            return false
        }
        i += 1
    }
    return true
}

function neturl_escape_path(text: string) -> string {
    return neturl_escape_with_mode(text, "path")
}

function neturl_escape_fragment(text: string) -> string {
    return neturl_escape_with_mode(text, "fragment")
}

function neturl_escape_userinfo(text: string) -> string {
    return neturl_escape_with_mode(text, "userinfo")
}

function neturl_zero() -> NeturlUrl {
    return NeturlUrl(
        scheme: "",
        opaque: "",
        user: Option.none,
        host: "",
        port: 0,
        path: "",
        raw_path: "",
        omit_host: false,
        force_query: false,
        query: "",
        fragment: "",
        raw_fragment: "")
}

function neturl_from_url(url: Url) -> NeturlUrl {
    return NeturlUrl(
        scheme: url.scheme,
        opaque: "",
        user: Option.none,
        host: url.host,
        port: url.port,
        path: url.path,
        raw_path: "",
        omit_host: false,
        force_query: false,
        query: url.query,
        fragment: url.fragment,
        raw_fragment: "")
}

function neturl_to_url(url: NeturlUrl) -> Url {
    let mutable path = url.path
    if path.length() == 0 then { path = "/" }
    return Url(
        scheme: url.scheme,
        host: url.host,
        port: url.port,
        path: path,
        query: url.query,
        fragment: url.fragment)
}

function neturl_url_clone(url: NeturlUrl) -> NeturlUrl {
    return NeturlUrl(
        scheme: url.scheme,
        opaque: url.opaque,
        user: url.user,
        host: url.host,
        port: url.port,
        path: url.path,
        raw_path: url.raw_path,
        omit_host: url.omit_host,
        force_query: url.force_query,
        query: url.query,
        fragment: url.fragment,
        raw_fragment: url.raw_fragment)
}

function neturl_with_user(url: NeturlUrl, user: Option<GurlUserinfo>) -> NeturlUrl {
    let mutable copy = neturl_url_clone(url)
    copy.user = user
    return copy
}

function neturl_url_user(url: NeturlUrl) -> Option<GurlUserinfo> {
    return url.user
}

function neturl_url_opaque(url: NeturlUrl) -> string {
    return url.opaque
}

function neturl_url_force_query(url: NeturlUrl) -> boolean {
    return url.force_query
}

function neturl_url_omit_host(url: NeturlUrl) -> boolean {
    return url.omit_host
}

function neturl_url_raw_path(url: NeturlUrl) -> string {
    return url.raw_path
}

function neturl_url_raw_fragment(url: NeturlUrl) -> string {
    return url.raw_fragment
}

function neturl_userinfo_present(url: NeturlUrl) -> boolean {
    when url.user is {
        Option.some(value: info) => { return true }
        Option.none => { return false }
    }
    return false
}

function neturl_escaped_path(url: NeturlUrl) -> string {
    if url.raw_path.length() > 0 and neturl_valid_encoded(url.raw_path, "path") then {
        when neturl_unescape_component(url.raw_path) is {
            Result.ok(value: decoded) => {
                if decoded == url.path then { return url.raw_path }
            }
            Result.error(problem: e) => { }
        }
    }
    if url.path == "*" then { return "*" }
    return neturl_escape_canonical(url.path, "path")
}

function neturl_escaped_fragment(url: NeturlUrl) -> string {
    if url.raw_fragment.length() > 0 and neturl_valid_encoded(url.raw_fragment, "fragment") then {
        when neturl_unescape_component(url.raw_fragment) is {
            Result.ok(value: decoded) => {
                if decoded == url.fragment then { return url.raw_fragment }
            }
            Result.error(problem: e) => { }
        }
    }
    return neturl_escape_canonical(url.fragment, "fragment")
}

function neturl_format_host_port(host: string, port: integer) -> string {
    let escaped_host = neturl_escape_host(host)
    let mutable out = new_string_builder()
    if strings.contains(host, ":") and not (strings.starts_with(host, "[") and strings.ends_with(host, "]")) then {
        out.append("[")
        out.append(escaped_host)
        out.append("]")
    } else {
        out.append(escaped_host)
    }
    if port > 0 then {
        out.append(":")
        out.append(string(port))
    }
    return out.to_string()
}

function neturl_url_string(url: NeturlUrl) -> string {
    let mutable out = new_string_builder()
    if url.scheme.length() > 0 then {
        out.append(url.scheme)
        out.append(":")
    }
    let has_authority = url.host.length() > 0 or url.port > 0 or neturl_userinfo_present(url)
    if url.opaque.length() > 0 then {
        out.append(url.opaque)
    } else {
        if url.scheme.length() > 0 or has_authority then {
            let omit_authority = url.omit_host and url.host.length() == 0 and url.port == 0 and not neturl_userinfo_present(url)
            if not omit_authority then {
                if url.host.length() > 0 or url.port > 0 or url.path.length() > 0 or neturl_userinfo_present(url) then {
                    out.append("//")
                }
                when url.user is {
                    Option.some(value: info) => {
                        out.append(gurlx.userinfo_string(info))
                        out.append("@")
                    }
                    Option.none => { }
                }
                if url.host.length() > 0 or url.port > 0 then {
                    out.append(neturl_format_host_port(url.host, url.port))
                }
            }
        }
        let mutable path = neturl_escaped_path(url)
        if url.omit_host and url.host.length() == 0 and url.port == 0 and not neturl_userinfo_present(url) and strings.starts_with(path, "//") then {
            out.append("%2F")
            path = path[from 1 until path.length()]
        }
        if path.length() > 0 and path[0] != '/' and (url.host.length() > 0 or url.port > 0) then {
            out.append("/")
        }
        if out.to_string().length() == 0 then {
            let mutable seg_end = path.length()
            when strings.find(path, "/") is {
                Option.some(value: pos) => { seg_end = pos }
                Option.none => { }
            }
            let first_seg = path[from 0 until seg_end]
            if strings.contains(first_seg, ":") then {
                out.append("./")
            }
        }
        out.append(path)
    }
    if url.query.length() > 0 or url.force_query then {
        out.append("?")
        out.append(url.query)
    }
    if url.fragment.length() > 0 then {
        out.append("#")
        out.append(neturl_escaped_fragment(url))
    }
    return out.to_string()
}

function neturl_request_uri(url: NeturlUrl) -> string {
    let mutable result = url.opaque
    if result.length() == 0 then {
        result = neturl_escaped_path(url)
        if result.length() == 0 then { result = "/" }
    } else if strings.starts_with(result, "//") then {
        result = url.scheme + ":" + result
    }
    if url.force_query or url.query.length() > 0 then {
        result = result + "?" + url.query
    }
    return result
}

function neturl_redacted(url: NeturlUrl) -> string {
    let mutable copy = neturl_url_clone(url)
    when url.user is {
        Option.some(value: info) => {
            let (password, has_password) = gurlx.password(info)
            if has_password then {
                copy.user = Option.some(value: gurlx.user_password(gurlx.username(info), "xxxxx"))
            }
        }
        Option.none => { }
    }
    return neturl_url_string(copy)
}

function neturl_is_abs(url: NeturlUrl) -> boolean {
    return url.scheme.length() > 0
}

function neturl_hostname(url: NeturlUrl) -> string {
    return url.host
}

function neturl_port_string(url: NeturlUrl) -> string {
    if url.port > 0 then { return string(url.port) }
    return ""
}

function neturl_marshal_binary(url: NeturlUrl) -> Bytes {
    return bytes.from_string(neturl_url_string(url))
}

function neturl_append_binary(url: NeturlUrl, existing: Bytes) -> Bytes {
    bytes.append_string(existing, neturl_url_string(url))
    return existing
}

function neturl_unmarshal_binary(data: Bytes) -> Result<NeturlUrl, Error> {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return neturl_parse(text) }
        Result.error(problem: e) => {
            return Result.error(problem: neturl_invalid("net/url: cannot unmarshal binary into URL"))
        }
    }
}

function neturl_parse_port_text(text: string) -> Result<integer, Error> {
    if text.length() == 0 then {
        return Result.ok(value: 0)
    }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: neturl_invalid("net/url: invalid port after host"))
        }
        value = value * 10 + (code - 48)
        if value > 65535 then {
            return Result.error(problem: neturl_invalid("net/url: invalid port after host"))
        }
        i += 1
    }
    return Result.ok(value: value)
}

function neturl_valid_optional_port_text(text: string) -> boolean {
    if text.length() == 0 then { return true }
    if text[0] != ':' then { return false }
    let mutable i = 1
    while i < text.length() {
        let code = text[i] as integer
        if code < 48 or code > 57 then { return false }
        i += 1
    }
    return true
}

function neturl_parse_host(scheme: string, host_port: string) -> Result<(string, integer), Error> {
    let mutable open_pos = -1
    when strings.last_index_char(host_port, '[') is {
        Option.some(value: pos) => { open_pos = pos }
        Option.none => { }
    }
    if open_pos > 0 then {
        return Result.error(problem: neturl_invalid("net/url: invalid IP-literal"))
    }
    if open_pos == 0 then {
        let mutable close_pos = -1
        when strings.last_index_char(host_port, ']') is {
            Option.some(value: pos) => { close_pos = pos }
            Option.none => { }
        }
        if close_pos < 0 then {
            return Result.error(problem: neturl_invalid("net/url: missing ']' in host"))
        }
        let colon_port = host_port[from close_pos + 1 until host_port.length()]
        if not neturl_valid_optional_port_text(colon_port) then {
            return Result.error(problem: neturl_invalid("net/url: invalid port after host"))
        }
        let mutable port = 0
        if colon_port.length() > 1 then {
            let port_result = neturl_parse_port_text(colon_port[from 1 until colon_port.length()])
            when port_result is {
                Result.ok(value: pvalue) => { port = pvalue }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        let hostname = host_port[from 1 until close_pos]
        let mutable unescaped_hostname = ""
        let mutable zone_pos = -1
        when strings.find(hostname, "%25") is {
            Option.some(value: pos) => { zone_pos = pos }
            Option.none => { }
        }
        if zone_pos >= 0 then {
            let host_part = hostname[from 0 until zone_pos]
            let zone_part = hostname[from zone_pos until hostname.length()]
            let host_result = neturl_unescape_with_mode(host_part, "host")
            let zone_result = neturl_unescape_with_mode(zone_part, "zone")
            let mutable hp = ""
            let mutable zp = ""
            when host_result is {
                Result.ok(value: v) => { hp = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when zone_result is {
                Result.ok(value: v) => { zp = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            unescaped_hostname = hp + zp
        } else {
            let host_result = neturl_unescape_with_mode(hostname, "host")
            when host_result is {
                Result.ok(value: v) => { unescaped_hostname = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        when netip.parse_addr(unescaped_hostname) is {
            Result.error(problem: e) => {
                return Result.error(problem: neturl_invalid("net/url: invalid host: " + unescaped_hostname))
            }
            Result.ok(value: ip) => {
                if netip.addr_is4(ip) then {
                    return Result.error(problem: neturl_invalid("net/url: invalid IP-literal"))
                }
            }
        }
        return Result.ok(value: (unescaped_hostname, port))
    }
    let mutable colon_pos = -1
    when strings.find(host_port, ":") is {
        Option.some(value: pos) => { colon_pos = pos }
        Option.none => { }
    }
    if colon_pos >= 0 then {
        if strings.contains(host_port[from colon_pos + 1 until host_port.length()], ":") then {
            return Result.error(problem: neturl_invalid("net/url: invalid port after host"))
        }
        let host_part = host_port[from 0 until colon_pos]
        let colon_port = host_port[from colon_pos until host_port.length()]
        if not neturl_valid_optional_port_text(colon_port) then {
            return Result.error(problem: neturl_invalid("net/url: invalid port after host"))
        }
        let mutable port = 0
        if colon_port.length() > 1 then {
            let port_result = neturl_parse_port_text(colon_port[from 1 until colon_port.length()])
            when port_result is {
                Result.ok(value: pvalue) => { port = pvalue }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        let host_result = neturl_unescape_with_mode(host_part, "host")
        when host_result is {
            Result.ok(value: host) => { return Result.ok(value: (host, port)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let host_result = neturl_unescape_with_mode(host_port, "host")
    when host_result is {
        Result.ok(value: host) => { return Result.ok(value: (host, 0)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: (host_port, 0))
}

function neturl_parse_authority(authority: string, scheme: string = "") -> Result<(Option<GurlUserinfo>, string, integer), Error> {
    let mutable user: Option<GurlUserinfo> = Option.none
    let mutable hostport = authority
    let mutable userinfo_raw = ""
    let mutable has_userinfo = false
    when strings.last_index_char(authority, '@') is {
        Option.some(value: pos) => {
            userinfo_raw = authority[from 0 until pos]
            hostport = authority[from pos + 1 until authority.length()]
            has_userinfo = true
        }
        Option.none => { }
    }
    let host_result = neturl_parse_host(scheme, hostport)
    let mutable host = ""
    let mutable port = 0
    when host_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: hp) => {
            let (h, p) = hp
            host = h
            port = p
        }
    }
    if has_userinfo then {
        if not neturl_valid_userinfo(userinfo_raw) then {
            return Result.error(problem: neturl_invalid("net/url: invalid userinfo"))
        }
        let mutable colon_pos = -1
        when strings.find(userinfo_raw, ":") is {
            Option.some(value: pos) => { colon_pos = pos }
            Option.none => { }
        }
        if colon_pos >= 0 then {
            let raw_user = userinfo_raw[from 0 until colon_pos]
            let raw_pass = userinfo_raw[from colon_pos + 1 until userinfo_raw.length()]
            let decoded_user = neturl_unescape_with_mode(raw_user, "userinfo")
            let decoded_pass = neturl_unescape_with_mode(raw_pass, "userinfo")
            let mutable user_text = ""
            let mutable pass_text = ""
            when decoded_user is {
                Result.ok(value: v) => { user_text = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when decoded_pass is {
                Result.ok(value: v) => { pass_text = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            user = Option.some(value: gurlx.user_password(user_text, pass_text))
        } else {
            let decoded_user = neturl_unescape_with_mode(userinfo_raw, "userinfo")
            when decoded_user is {
                Result.ok(value: user_text) => {
                    user = Option.some(value: gurlx.userinfo(user_text))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    return Result.ok(value: (user, host, port))
}

function neturl_get_scheme(text: string) -> Result<(string, string), Error> {
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        let letter = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
        if letter then {
            i += 1
            continue
        }
        let rest_ok = (code >= 48 and code <= 57) or code == 43 or code == 45 or code == 46
        if rest_ok and i > 0 then {
            i += 1
            continue
        }
        if code == 58 then {
            if i == 0 then {
                return Result.error(problem: neturl_invalid("net/url: missing protocol scheme"))
            }
            return Result.ok(value: (text[from 0 until i], text[from i + 1 until text.length()]))
        }
        return Result.ok(value: ("", text))
    }
    return Result.ok(value: ("", text))
}

function neturl_has_scheme_prefix(text: string) -> integer {
    // Returns the index of ':' when text starts with a valid scheme, else -1.
    if text.length() == 0 then { return -1 }
    let first = text[0] as integer
    let first_ok = (first >= 65 and first <= 90) or (first >= 97 and first <= 122)
    if not first_ok then { return -1 }
    let mutable i = 1
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code == 58 then { return i }
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 43 or code == 45 or code == 46
        if not ok then { return -1 }
        i += 1
    }
    return -1
}

function neturl_set_path(mutable url: NeturlUrl, raw_path_text: string) -> Result<unit, Error> {
    let decoded = neturl_unescape_component(raw_path_text)
    when decoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: path_text) => {
            url.path = path_text
            let canonical = neturl_escape_canonical(path_text, "path")
            if raw_path_text == canonical then {
                url.raw_path = ""
            } else {
                url.raw_path = raw_path_text
            }
        }
    }
    return Result.ok(value: ())
}

function neturl_parse_core(text: string, allow_relative: boolean) -> Result<NeturlUrl, Error> {
    let checked = neturl_validate_escapes(text)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if text.length() == 0 and not allow_relative then {
        return Result.error(problem: neturl_invalid("net/url: empty url"))
    }
    let mutable url = neturl_zero()
    if text == "*" then {
        url.path = "*"
        return Result.ok(value: url)
    }
    let mutable rest = text
    let scheme_result = neturl_get_scheme(rest)
    when scheme_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: parts) => {
            let (scheme_text, after_scheme) = parts
            url.scheme = strings.to_ascii_lower(scheme_text)
            rest = after_scheme
        }
    }
    if allow_relative then {
        // Parse() splits the fragment before parsing the rest.
        when strings.find(rest, "#") is {
            Option.some(value: pos) => {
                let raw_frag = rest[from pos + 1 until rest.length()]
                rest = rest[from 0 until pos]
                if raw_frag.length() > 0 then {
                    let decoded = neturl_unescape_component(raw_frag)
                    when decoded is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: frag_text) => {
                            url.fragment = frag_text
                            let canonical_frag = neturl_escape_canonical(frag_text, "fragment")
                            if raw_frag == canonical_frag then {
                                url.raw_fragment = ""
                            } else {
                                url.raw_fragment = raw_frag
                            }
                        }
                    }
                }
            }
            Option.none => { }
        }
    }
    if allow_relative and url.scheme.length() == 0 and rest == "*" then {
        url.path = "*"
        return Result.ok(value: url)
    }
    // Query is cut before the opaque/authority split.
    when strings.find(rest, "?") is {
        Option.some(value: pos) => {
            url.query = rest[from pos + 1 until rest.length()]
            if url.query.length() == 0 then { url.force_query = true }
            rest = rest[from 0 until pos]
        }
        Option.none => { }
    }
    if not strings.starts_with(rest, "/") then {
        if url.scheme.length() > 0 then {
            url.opaque = rest
            return Result.ok(value: url)
        }
        if not allow_relative then {
            return Result.error(problem: neturl_invalid("net/url: invalid URI for request"))
        }
        let mutable seg_end = rest.length()
        when strings.find(rest, "/") is {
            Option.some(value: pos) => { seg_end = pos }
            Option.none => { }
        }
        let segment = rest[from 0 until seg_end]
        if strings.contains(segment, ":") then {
            return Result.error(problem: neturl_invalid("net/url: first path segment in URL cannot contain colon"))
        }
    }
    let authority_condition = (url.scheme.length() > 0 or (allow_relative and not strings.starts_with(rest, "///"))) and strings.starts_with(rest, "//")
    if authority_condition then {
        let after = rest[from 2 until rest.length()]
        let mutable auth_end = after.length()
        let mutable i = 0
        while i < after.length() {
            if after[i] == '/' then {
                auth_end = i
                break
            }
            i += 1
        }
        let authority = after[from 0 until auth_end]
        let parsed_authority = neturl_parse_authority(authority, url.scheme)
        when parsed_authority is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: parts) => {
                let (user, host, port) = parts
                url.user = user
                url.host = host
                url.port = port
            }
        }
        let path_raw = after[from auth_end until after.length()]
        let set_result = neturl_set_path(url, path_raw)
        when set_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: url)
    }
    if url.scheme.length() > 0 and strings.starts_with(rest, "/") then {
        url.omit_host = true
    }
    let set_result = neturl_set_path(url, rest)
    when set_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: url)
}

function neturl_parse(text: string) -> Result<NeturlUrl, Error> {
    return neturl_parse_core(text, true)
}

function neturl_parse_request_uri(text: string) -> Result<NeturlUrl, Error> {
    return neturl_parse_core(text, false)
}

function neturl_parse_url(base: NeturlUrl, ref_text: string) -> Result<NeturlUrl, Error> {
    let parsed = neturl_parse(ref_text)
    when parsed is {
        Result.ok(value: ref) => { return Result.ok(value: neturl_resolve_reference(base, ref)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function neturl_remove_dot_segments(path: string) -> string {
    let mutable input = path
    let mutable out: [string] = []
    while input.length() > 0 {
        if strings.starts_with(input, "../") then {
            input = input[from 3 until input.length()]
        } else if strings.starts_with(input, "./") then {
            input = input[from 2 until input.length()]
        } else if strings.starts_with(input, "/./") then {
            input = "/" + input[from 3 until input.length()]
        } else if input == "/." then {
            input = "/"
        } else if strings.starts_with(input, "/../") then {
            input = "/" + input[from 4 until input.length()]
            if out.length() > 0 then { let mutable removed = out.pop() }
        } else if input == "/.." then {
            input = "/"
            if out.length() > 0 then { let mutable removed = out.pop() }
        } else if input == "." or input == ".." then {
            input = ""
        } else {
            let mutable end = 0
            if strings.starts_with(input, "/") then {
                // Keep the leading slash in the output segment.
                end = 1
            }
            while end < input.length() and input[end] != '/' {
                end += 1
            }
            out.push(input[from 0 until end])
            input = input[from end until input.length()]
        }
    }
    let mutable result = new_string_builder()
    let mutable i = 0
    while i < out.length() {
        result.append(out[i])
        i += 1
    }
    return result.to_string()
}

function neturl_merge_path(base_path: string, ref_path: string) -> string {
    if base_path.length() == 0 then {
        return "/" + ref_path
    }
    let slash = strings.last_index_char(base_path, '/')
    when slash is {
        Option.some(value: pos) => {
            return base_path[from 0 until pos + 1] + ref_path
        }
        Option.none => {
            return ref_path
        }
    }
    return ref_path
}

function neturl_ref_has_authority(ref: NeturlUrl) -> boolean {
    if ref.host.length() > 0 or ref.port > 0 then { return true }
    when ref.user is {
        Option.some(value: info) => { return true }
        Option.none => { }
    }
    return false
}

function neturl_resolve_path_string(base: string, ref: string) -> string {
    let mutable full = ""
    if ref.length() == 0 then {
        full = base
    } else if ref[0] != '/' then {
        let mutable prefix = ""
        when strings.last_index_char(base, '/') is {
            Option.some(value: pos) => { prefix = base[from 0 until pos + 1] }
            Option.none => { }
        }
        full = prefix + ref
    } else {
        full = ref
    }
    if full.length() == 0 then { return "" }
    let mutable dst = "/"
    let mutable remaining = full
    let mutable found = true
    let mutable elem = ""
    let mutable first = true
    while found {
        let mutable slash_pos = -1
        let mutable i = 0
        while i < remaining.length() {
            if remaining[i] == '/' then {
                slash_pos = i
                break
            }
            i += 1
        }
        if slash_pos >= 0 then {
            elem = remaining[from 0 until slash_pos]
            remaining = remaining[from slash_pos + 1 until remaining.length()]
            found = true
        } else {
            elem = remaining
            remaining = ""
            found = false
        }
        if elem == "." then {
            first = false
        } else if elem == ".." then {
            let mutable last_slash = -1
            let mutable k = 1
            while k < dst.length() {
                if dst[k] == '/' then { last_slash = k }
                k += 1
            }
            if last_slash >= 0 then {
                dst = dst[from 0 until last_slash]
            } else {
                dst = "/"
            }
            first = dst.length() == 1
        } else {
            if not first then { dst = dst + "/" }
            dst = dst + elem
            first = false
        }
    }
    if elem == "." or elem == ".." then {
        dst = dst + "/"
    }
    if dst.length() > 1 and dst[1] == '/' then {
        return dst[from 1 until dst.length()]
    }
    return dst
}

function neturl_set_resolved_path(mutable target: NeturlUrl, raw_input: string) {
    when neturl_unescape_component(raw_input) is {
        Result.ok(value: p) => {
            target.path = p
            let canonical = neturl_escape_canonical(p, "path")
            if raw_input == canonical then {
                target.raw_path = ""
            } else {
                target.raw_path = raw_input
            }
        }
        Result.error(problem: e) => {
            target.path = raw_input
            target.raw_path = ""
        }
    }
}

function neturl_resolve_reference(base: NeturlUrl, ref: NeturlUrl) -> NeturlUrl {
    let mutable target = neturl_url_clone(ref)
    if ref.scheme.length() == 0 then {
        target.scheme = base.scheme
    }
    if ref.scheme.length() > 0 or ref.host.length() > 0 or ref.port > 0 or neturl_userinfo_present(ref) then {
        let resolved = neturl_resolve_path_string(neturl_escaped_path(ref), "")
        neturl_set_resolved_path(target, resolved)
        return target
    }
    if ref.opaque.length() > 0 then {
        target.user = Option.none
        target.host = ""
        target.port = 0
        target.path = ""
        target.raw_path = ""
        return target
    }
    if ref.path.length() == 0 and not ref.force_query and ref.query.length() == 0 then {
        target.query = base.query
        target.force_query = base.force_query
        if ref.fragment.length() == 0 then {
            target.fragment = base.fragment
            target.raw_fragment = base.raw_fragment
        }
    }
    if ref.path.length() == 0 and base.opaque.length() > 0 then {
        target.opaque = base.opaque
        target.user = Option.none
        target.host = ""
        target.port = 0
        target.path = ""
        target.raw_path = ""
        return target
    }
    target.host = base.host
    target.port = base.port
    target.user = base.user
    let resolved = neturl_resolve_path_string(neturl_escaped_path(base), neturl_escaped_path(ref))
    neturl_set_resolved_path(target, resolved)
    return target
}

// ---- net/url error accessors over gurlx's error records ----

function neturl_error_op(problem: GurlUrlError) -> string {
    return problem.op
}

function neturl_error_url(problem: GurlUrlError) -> string {
    return problem.url_text
}

function neturl_error_temporary(problem: GurlUrlError) -> boolean {
    return problem.temporary
}

function neturl_error_timeout(problem: GurlUrlError) -> boolean {
    return problem.timeout
}

function neturl_error_new(op: string, url_text: string, err_message: string) -> GurlUrlError {
    return gurlx.url_error_new(op, url_text, err_message)
}

function neturl_userinfo_from_url(url: NeturlUrl) -> Option<GurlUserinfo> {
    return url.user
}

function neturl_url_with_opaque(url: NeturlUrl, opaque: string) -> NeturlUrl {
    let mutable copy = neturl_url_clone(url)
    copy.opaque = opaque
    return copy
}

function neturl_url_with_force_query(url: NeturlUrl, force_query: boolean) -> NeturlUrl {
    let mutable copy = neturl_url_clone(url)
    copy.force_query = force_query
    return copy
}

function neturl_url_with_omit_host(url: NeturlUrl, omit_host: boolean) -> NeturlUrl {
    let mutable copy = neturl_url_clone(url)
    copy.omit_host = omit_host
    return copy
}

function neturl_query_escape(text: string) -> string {
    let encoded = http.query_escape(text)
    return strings.replace(encoded, "%20", "+")
}

function neturl_query_unescape(text: string) -> Result<string, Error> {
    let with_spaces = strings.replace(text, "+", " ")
    return http.query_unescape(with_spaces)
}

function neturl_url_host(url: NeturlUrl) -> string {
    return neturl_format_host_port(url.host, url.port)
}

function neturl_url_query(url: NeturlUrl) -> Result<QueryValues, Error> {
    return http.query_parse(url.query)
}

function neturl_url_join_path(url: NeturlUrl, elements: [string]) -> Result<NeturlUrl, Error> {
    let mutable copy = neturl_url_clone(url)
    copy.path = http.join_path(copy.path, elements)
    copy.raw_path = ""
    return Result.ok(value: copy)
}
