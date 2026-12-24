// X standard library: Go net/url extensions (module gurlx)
//
// Extends the core http.Url model with Go net/url features that the base
// http.Url record does not carry: userinfo, opaque, force-query, omit-host,
// raw path/fragment and source-form escaping, redaction, binary/text
// marshaling and reference resolution.  URL parsing/escaping uses the
// genuine http percent-encoding routines.

module gurlx

import bytes
import errors
import http
import strings

record GurlInfo {
    user: GurlUserinfo,
    opaque: string,
    force_query: boolean,
    omit_host: boolean,
    raw_path: string,
    raw_fragment: string,
}

record GurlUserinfo {
    username: string,
    password: string,
    has_password: boolean,
}

function gurlx_unescape_text(text: string) -> string {
    // Userinfo/path unescaping preserves '+' (unlike query form decoding).
    let protected = strings.replace(text, "+", "%2B")
    when http.query_unescape(protected) is {
        Result.ok(value: decoded) => { return decoded }
        Result.error(problem: e) => { return text }
    }
    return text
}

function gurlx_userinfo_char_allowed(code: integer) -> boolean {
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    if code == 36 or code == 38 or code == 43 or code == 44 or code == 45 or code == 46 then { return true }
    if code == 59 or code == 61 or code == 95 or code == 126 then { return true }
    return false
}

function gurlx_hex_char(value: integer) -> character {
    if value < 10 then { return (48 + value) as character }
    return (65 + value - 10) as character
}

function gurlx_percent_encode_userinfo(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let mutable code = ch as integer
        if gurlx_userinfo_char_allowed(code) then {
            out.append_char(ch)
        } else {
            if code < 0 or code > 1114111 or (code >= 55296 and code <= 57343) then { code = 65533 }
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
            let mutable j = 0
            while j < bytes.length(raw_bytes) {
                let b = _runtime_bytes_get(raw_bytes, j) & 255
                out.append_char('%')
                out.append_char(gurlx_hex_char((b >> 4) & 15))
                out.append_char(gurlx_hex_char(b & 15))
                j += 1
            }
        }
        i += 1
    }
    return out.to_string()
}

function gurlx_userinfo(username: string) -> GurlUserinfo {
    return GurlUserinfo(username: username, password: "", has_password: false)
}

function gurlx_user_password(username: string, password: string) -> GurlUserinfo {
    return GurlUserinfo(username: username, password: password, has_password: true)
}

function gurlx_username(info: GurlUserinfo) -> string {
    return info.username
}

function gurlx_password(info: GurlUserinfo) -> (string, boolean) {
    return (info.password, info.has_password)
}

function gurlx_userinfo_string(info: GurlUserinfo) -> string {
    let name = gurlx_percent_encode_userinfo(info.username)
    if not info.has_password then {
        return name
    }
    let secret = gurlx_percent_encode_userinfo(info.password)
    return name + ":" + secret
}

function gurlx_userinfo_from_text(text: string) -> GurlUserinfo {
    let colon = strings.find(text, ":")
    when colon is {
        Option.some(value: pos) => {
            let name = text[from 0 until pos]
            let secret = text[from pos + 1 until text.length()]
            return GurlUserinfo(
                username: gurlx_unescape_text(name),
                password: gurlx_unescape_text(secret),
                has_password: true)
        }
        Option.none => {
            return GurlUserinfo(
                username: gurlx_unescape_text(text),
                password: "",
                has_password: false)
        }
    }
}

function gurlx_escaped_path(url: Url) -> string {
    return http.percent_encode(url.path, true)
}

function gurlx_escaped_fragment(url: Url) -> string {
    if url.fragment.length() == 0 then { return "" }
    return http.percent_encode(url.fragment, false)
}

function gurlx_redacted(url: Url) -> string {
    let base = http.url_to_string(url)
    let at = strings.find(base, "@")
    when at is {
        Option.some(value: pos) => {
            let scheme_end = strings.find(base, "://")
            let mutable start_idx = -1
            when scheme_end is {
                Option.some(value: start) => { start_idx = start }
                Option.none => { return base }
            }
            let prefix = base[from 0 until start_idx + 3]
            let rest = base[from pos until base.length()]
            return prefix + "xxxxx" + rest
        }
        Option.none => { return base }
    }
    return base
}

function gurlx_resolve_path(base_path: string, ref_path: string) -> string {
    if ref_path.length() == 0 then {
        if base_path.length() == 0 then { return "/" }
        return base_path
    }
    if ref_path[0] == '/' then {
        return gurlx_clean_path(ref_path)
    }
    if base_path.length() == 0 then {
        return gurlx_clean_path("/" + ref_path)
    }
    let slash = strings.last_index_char(base_path, '/')
    let mutable dir = "/"
    when slash is {
        Option.some(value: pos) => { dir = base_path[from 0 until pos + 1] }
        Option.none => { dir = "/" }
    }
    return gurlx_clean_path(dir + ref_path)
}

function gurlx_clean_path(path: string) -> string {
    let segments = strings.split(path, "/")
    let mutable stack: [string] = []
    let mutable i = 0
    while i < segments.length() {
        let seg = segments[i]
        if seg == "." or seg.length() == 0 then {
            i += 1
            continue
        }
        if seg == ".." then {
            if stack.length() > 0 then { let mutable removed = stack.pop() }
        } else {
            stack.push(seg)
        }
        i += 1
    }
    let mutable out = new_string_builder()
    out.append("/")
    let mutable j = 0
    while j < stack.length() {
        if j > 0 then { out.append("/") }
        out.append(stack[j])
        j += 1
    }
    return out.to_string()
}

function gurlx_resolve_reference(base: Url, ref: Url) -> Url {
    let mutable scheme = base.scheme
    let mutable host = base.host
    let mutable port = base.port
    let mutable path = base.path
    let mutable query = base.query
    let mutable fragment = ref.fragment
    if ref.scheme.length() > 0 then {
        scheme = ref.scheme
        host = ref.host
        port = ref.port
        path = ref.path
        query = ref.query
    } else {
        if ref.host.length() > 0 then {
            host = ref.host
            port = ref.port
            path = ref.path
            query = ref.query
        } else {
            if ref.path.length() > 0 then {
                path = gurlx_resolve_path(base.path, ref.path)
            }
            if ref.query.length() > 0 then { query = ref.query }
        }
    }
    return Url(scheme: scheme, host: host, port: port, path: path, query: query, fragment: fragment)
}

function gurlx_url_append_binary(url: Url, existing: Bytes) -> Bytes {
    bytes.append_string(existing, http.url_to_string(url))
    return existing
}

function gurlx_url_marshal_binary(url: Url) -> Bytes {
    let out = bytes.new(0)
    return gurlx_url_append_binary(url, out)
}

function gurlx_url_unmarshal_binary(data: Bytes) -> Result<Url, Error> {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return http.parse_url(text) }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "url: cannot unmarshal binary into URL"))
        }
    }
}

function gurlx_url_parse(base: Url, ref_text: string) -> Result<Url, Error> {
    when http.parse_url(ref_text) is {
        Result.ok(value: ref) => { return Result.ok(value: gurlx_resolve_reference(base, ref)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// ---- net/url error types ----

record GurlUrlError {
    op: string,
    url_text: string,
    err_message: string,
    temporary: boolean,
    timeout: boolean,
}

record GurlEscapeError {
    message: string,
}

record GurlInvalidHostError {
    message: string,
}

function gurlx_url_error_new(op: string, url_text: string, err_message: string) -> GurlUrlError {
    return GurlUrlError(op: op, url_text: url_text, err_message: err_message, temporary: false, timeout: false)
}

function gurlx_url_error_error(e: GurlUrlError) -> string {
    return e.op + " \"" + e.url_text + "\": " + e.err_message
}

function gurlx_url_error_unwrap(e: GurlUrlError) -> string {
    return e.err_message
}

function gurlx_escape_error_new(message: string) -> GurlEscapeError {
    return GurlEscapeError(message: message)
}

function gurlx_escape_error_error(e: GurlEscapeError) -> string {
    return e.message
}

function gurlx_invalid_host_error_new(message: string) -> GurlInvalidHostError {
    return GurlInvalidHostError(message: message)
}

function gurlx_invalid_host_error_error(e: GurlInvalidHostError) -> string {
    return e.message
}
