// X standard library compatibility layer: Zig HTTP helpers (module zighttpapi)
//
// Method property predicates, status classification, header iteration,
// chunked transfer helpers and thin wrappers over X's http/network modules.

module zighttpapi

import http
import network
import strings
import lists
import bytes
import base64
import format
import errors
import os
import filesystem

function zighttpapi_method_safe(method: string) -> boolean {
    let m = strings_to_ascii_upper(method)
    return m == "GET" or m == "HEAD" or m == "OPTIONS" or m == "TRACE"
}

function zighttpapi_method_idempotent(method: string) -> boolean {
    let m = strings_to_ascii_upper(method)
    return zighttpapi_method_safe(m) or m == "PUT" or m == "DELETE"
}

function zighttpapi_method_cacheable(method: string) -> boolean {
    let m = strings_to_ascii_upper(method)
    return m == "GET" or m == "HEAD" or m == "POST"
}

function zighttpapi_method_request_has_body(method: string) -> boolean {
    let m = strings_to_ascii_upper(method)
    return m == "POST" or m == "PUT" or m == "PATCH"
}

function zighttpapi_method_response_has_body(method: string) -> boolean {
    return strings_to_ascii_upper(method) != "HEAD"
}

function zighttpapi_status_class(code: integer) -> integer {
    return code / 100
}

function zighttpapi_content_encoding_from_string(text: string) -> integer {
    let value = strings_to_ascii_lower(strings_trim(text))
    if value == "identity" then { return 0 }
    if value == "gzip" then { return 1 }
    if value == "deflate" then { return 2 }
    if value == "zstd" then { return 3 }
    return 0
}

function zighttpapi_content_encoding_min_buffer_capacity(encoding: integer) -> integer {
    if encoding == 1 then { return 1024 }
    if encoding == 2 then { return 1024 }
    if encoding == 3 then { return 4096 }
    return 64
}

function zighttpapi_header_iterator_init(headers: HttpHeaders) -> HttpHeaders {
    return headers
}

function zighttpapi_header_next(headers: HttpHeaders, index: integer) -> Option<HttpHeader> {
    if index < 0 or index >= headers.items.length() then { return Option.none }
    return Option.some(value: headers.items[index])
}

function zighttpapi_encode_chunked(data: Bytes) -> Bytes {
    let out = bytes_new(bytes.length(data) + 16)
    let header = format_integer(bytes_length(data), 16) + "\r\n"
    bytes_append_string(out, header)
    bytes_append_bytes(out, data)
    bytes_append_string(out, "\r\n")
    return out
}

function zighttpapi_end_chunked() -> Bytes {
    return bytes_from_string("0\r\n\r\n")
}

function zighttpapi_basic_auth_value(user: string, password: string) -> string {
    return "Basic " + base64_encode(bytes.from_string(user + ":" + password))
}

function zighttpapi_basic_auth_value_length(user: string, password: string) -> integer {
    return zighttpapi_basic_auth_value(user, password).length()
}

function zighttpapi_basic_auth_write(user: string, password: string, out: Bytes) -> Bytes {
    bytes_append_string(out, zighttpapi_basic_auth_value(user, password))
    return out
}

function zighttpapi_redirect_behavior_init(limit: integer) -> integer {
    return limit
}

function zighttpapi_redirect_remaining(limit: integer) -> integer {
    return limit
}

function zighttpapi_redirect_subtract_one(limit: integer) -> integer {
    if limit <= 0 then { return 0 }
    return limit - 1
}

function zighttpapi_protocol_from_scheme(scheme: string) -> string {
    return strings_to_ascii_lower(scheme)
}

function zighttpapi_protocol_from_uri(uri: string) -> string {
    let parsed = http_parse_url(uri)
    when parsed is {
        Result.ok(value: url) => { return url.scheme }
        Result.error(problem: problem) => { return "" }
    }
    return ""
}

function zighttpapi_chunk_len_int(hex_text: string) -> Result<integer, Error> {
    return http_chunk_size_from_line(hex_text)
}

function zighttpapi_basic_auth_value_length_from_uri(uri: string) -> integer {
    let scheme_pos = strings_find(uri, "://")
    let mutable start = 0
    when scheme_pos is {
        Option.some(value: pos) => { start = pos + 3 }
        Option.none => { start = 0 }
    }
    let rest = uri[from start until uri.length()]
    let slash_pos = strings_index_char(rest, '/')
    let mutable authority_end = rest.length()
    when slash_pos is {
        Option.some(value: pos) => { authority_end = pos }
        Option.none => { authority_end = rest.length() }
    }
    let authority = rest[from 0 until authority_end]
    let at_pos = strings_last_index_char(authority, '@')
    let mutable credentials = ""
    when at_pos is {
        Option.some(value: pos) => { credentials = authority[from 0 until pos] }
        Option.none => { return 0 }
    }
    if credentials.length() == 0 then { return 0 }
    let cut = strings_cut(credentials, ":")
    when cut is {
        Option.some(value: pair) => {
            let (user, password) = pair
            return zighttpapi_basic_auth_value_length(user, password)
        }
        Option.none => {
            return zighttpapi_basic_auth_value_length(credentials, "")
        }
    }
    return 0
}

function zighttpapi_upgrade_requested(headers: HttpHeaders) -> boolean {
    let upgrade = http_headers_get(headers, "upgrade")
    let mutable has_upgrade = false
    when upgrade is {
        Option.some(value: value) => { has_upgrade = value.length() > 0 }
        Option.none => { has_upgrade = false }
    }
    if not has_upgrade then { return false }
    let connection = http_headers_get(headers, "connection")
    when connection is {
        Option.some(value: value) => {
            let lower = strings_to_ascii_lower(value)
            return strings_contains(lower, "upgrade")
        }
        Option.none => { return false }
    }
    return false
}

function zighttpapi_is_eliding(method: string) -> boolean {
    return strings_to_ascii_upper(method) == "HEAD"
}

function zighttpapi_proxy_from_env(names: [string]) -> string {
    let mutable i = 0
    while i < names.length() {
        let value = os_environment_or(names[i], "")
        if value.length() > 0 then { return value }
        i = i + 1
    }
    return ""
}

function zighttpapi_init_default_proxies() -> [Url] {
    let mutable out: [Url] = []
    let http_names = ["http_proxy", "HTTP_PROXY", "all_proxy", "ALL_PROXY"]
    let http_value = zighttpapi_proxy_from_env(http_names)
    if http_value.length() > 0 then {
        let parsed = http_parse_url(http_value)
        when parsed is {
            Result.ok(value: url) => { out.push(url) }
            Result.error(problem: e) => { }
        }
    }
    let https_names = ["https_proxy", "HTTPS_PROXY", "all_proxy", "ALL_PROXY"]
    let https_value = zighttpapi_proxy_from_env(https_names)
    if https_value.length() > 0 then {
        let parsed = http_parse_url(https_value)
        when parsed is {
            Result.ok(value: url) => { out.push(url) }
            Result.error(problem: e) => { }
        }
    }
    return out
}

function zighttpapi_limit_bytes(data: Bytes, limit: integer) -> Bytes {
    let length = bytes_length(data)
    let mutable count = length
    if limit >= 0 and limit < count then { count = limit }
    return bytes.slice(data, 0, count)
}

function zighttpapi_chunked_send_file(path: string, limit: integer) -> Result<Bytes, Error> {
    let read = filesystem_read_bytes(path)
    when read is {
        Result.ok(value: data) => {
            return Result.ok(value: zighttpapi_encode_chunked(zighttpapi_limit_bytes(data, limit)))
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "sendFile read failed"))
}

function zighttpapi_content_length_send_file(path: string, limit: integer) -> Result<Bytes, Error> {
    let read = filesystem_read_bytes(path)
    when read is {
        Result.ok(value: data) => {
            return Result.ok(value: zighttpapi_limit_bytes(data, limit))
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "sendFile read failed"))
}

function zighttpapi_eliding_send_file(path: string, limit: integer) -> Result<integer, Error> {
    let read = filesystem_read_bytes(path)
    when read is {
        Result.ok(value: data) => {
            return Result.ok(value: bytes_length(zighttpapi_limit_bytes(data, limit)))
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "sendFile read failed"))
}

function zighttpapi_none_send_file(path: string, limit: integer) -> Result<Bytes, Error> {
    let read = filesystem_read_bytes(path)
    when read is {
        Result.ok(value: data) => {
            return Result.ok(value: zighttpapi_limit_bytes(data, limit))
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "sendFile read failed"))
}

function zighttpapi_body_err(response: HttpResponse) -> Option<Error> {
    return Option.none
}
