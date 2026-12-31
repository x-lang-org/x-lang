// X standard library: HTTP/1.1 client/server subset and URL handling
// (module http)
//
// Supported scope: http URLs, case-insensitive headers, Content-Length
// bodies, chunked response/request decoding, and HTTP/1.1 persistent
// connections.  Single-message helpers accept Connection: close framing;
// the buffered reader/connection API (HttpReader / HttpServerConn /
// HttpClientConn) keeps unread bytes from a stream read so keep-alive and
// pipelined requests/responses are framed exactly, honors HEAD/1xx/204/304
// bodyless responses and Connection: close/keep-alive rules, and lets callers
// process several requests on one TcpStream.  TLS/HTTPS and redirects are
// outside this module.  The client adds Host, Connection and Content-Length
// headers when missing (Keep-Alive for persistent connections) and reads a
// response until it is complete.  Header names and values are validated to
// prevent request splitting.

module http

import bytes
import errors
import network
import strings
import utf8

// Standard HTTP method names.
constant HTTP_METHOD_GET = "GET"
constant HTTP_METHOD_HEAD = "HEAD"
constant HTTP_METHOD_POST = "POST"
constant HTTP_METHOD_PUT = "PUT"
constant HTTP_METHOD_PATCH = "PATCH"
constant HTTP_METHOD_DELETE = "DELETE"
constant HTTP_METHOD_CONNECT = "CONNECT"
constant HTTP_METHOD_OPTIONS = "OPTIONS"
constant HTTP_METHOD_TRACE = "TRACE"

// Common HTTP status codes.
constant HTTP_STATUS_ACCEPTED = 202
constant HTTP_STATUS_ALREADY_REPORTED = 208
constant HTTP_STATUS_BAD_GATEWAY = 502
constant HTTP_STATUS_BAD_REQUEST = 400
constant HTTP_STATUS_CONFLICT = 409
constant HTTP_STATUS_CONTINUE = 100
constant HTTP_STATUS_CREATED = 201
constant HTTP_STATUS_EARLY_HINTS = 103
constant HTTP_STATUS_EXPECTATION_FAILED = 417
constant HTTP_STATUS_FAILED_DEPENDENCY = 424
constant HTTP_STATUS_FORBIDDEN = 403
constant HTTP_STATUS_FOUND = 302
constant HTTP_STATUS_GATEWAY_TIMEOUT = 504
constant HTTP_STATUS_GONE = 410
constant HTTP_STATUS_HTTP_VERSION_NOT_SUPPORTED = 505
constant HTTP_STATUS_IM_USED = 226
constant HTTP_STATUS_INSUFFICIENT_STORAGE = 507
constant HTTP_STATUS_INTERNAL_SERVER_ERROR = 500
constant HTTP_STATUS_LENGTH_REQUIRED = 411
constant HTTP_STATUS_LOCKED = 423
constant HTTP_STATUS_LOOP_DETECTED = 508
constant HTTP_STATUS_METHOD_NOT_ALLOWED = 405
constant HTTP_STATUS_MISDIRECTED_REQUEST = 421
constant HTTP_STATUS_MOVED_PERMANENTLY = 301
constant HTTP_STATUS_MULTI_STATUS = 207
constant HTTP_STATUS_MULTIPLE_CHOICES = 300
constant HTTP_STATUS_NETWORK_AUTHENTICATION_REQUIRED = 511
constant HTTP_STATUS_NO_CONTENT = 204
constant HTTP_STATUS_NON_AUTHORITATIVE_INFO = 203
constant HTTP_STATUS_NOT_ACCEPTABLE = 406
constant HTTP_STATUS_NOT_EXTENDED = 510
constant HTTP_STATUS_NOT_FOUND = 404
constant HTTP_STATUS_NOT_IMPLEMENTED = 501
constant HTTP_STATUS_NOT_MODIFIED = 304
constant HTTP_STATUS_OK = 200
constant HTTP_STATUS_PARTIAL_CONTENT = 206
constant HTTP_STATUS_PAYMENT_REQUIRED = 402
constant HTTP_STATUS_PERMANENT_REDIRECT = 308
constant HTTP_STATUS_PRECONDITION_FAILED = 412
constant HTTP_STATUS_PRECONDITION_REQUIRED = 428
constant HTTP_STATUS_PROCESSING = 102
constant HTTP_STATUS_PROXY_AUTH_REQUIRED = 407
constant HTTP_STATUS_REQUEST_ENTITY_TOO_LARGE = 413
constant HTTP_STATUS_REQUEST_HEADER_FIELDS_TOO_LARGE = 431
constant HTTP_STATUS_REQUEST_TIMEOUT = 408
constant HTTP_STATUS_REQUEST_URI_TOO_LONG = 414
constant HTTP_STATUS_REQUESTED_RANGE_NOT_SATISFIABLE = 416
constant HTTP_STATUS_RESET_CONTENT = 205
constant HTTP_STATUS_SEE_OTHER = 303
constant HTTP_STATUS_SERVICE_UNAVAILABLE = 503
constant HTTP_STATUS_SWITCHING_PROTOCOLS = 101
constant HTTP_STATUS_TEAPOT = 418
constant HTTP_STATUS_TEMPORARY_REDIRECT = 307
constant HTTP_STATUS_TOO_EARLY = 425
constant HTTP_STATUS_TOO_MANY_REQUESTS = 429
constant HTTP_STATUS_UNAUTHORIZED = 401
constant HTTP_STATUS_UNAVAILABLE_FOR_LEGAL_REASONS = 451
constant HTTP_STATUS_UNPROCESSABLE_ENTITY = 422
constant HTTP_STATUS_UNSUPPORTED_MEDIA_TYPE = 415
constant HTTP_STATUS_UPGRADE_REQUIRED = 426
constant HTTP_STATUS_USE_PROXY = 305
constant HTTP_STATUS_VARIANT_ALSO_NEGOTIATES = 506

record Url {
    scheme: string,
    host: string,
    port: integer,
    path: string,
    query: string,
    fragment: string,
}

record HttpHeader {
    name: string,
    value: string,
}

record HttpHeaders {
    items: [HttpHeader],
}

record HttpRequest {
    method: string,
    url: Url,
    headers: HttpHeaders,
    body: Bytes,
}

record HttpResponse {
    status_code: integer,
    reason: string,
    headers: HttpHeaders,
    body: Bytes,
}

record HostPort {
    host: string,
    port: integer,
}

record HttpFraming {
    kind: integer,
    length: integer,
}

record HttpStreamReader {
    stream: TcpStream,
    buffer: Bytes,
}

function http_error(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}

function http_input_error(message: string) -> Error {
    return http_error(ErrorKind.invalid_input, message)
}

function http_data_error(message: string) -> Error {
    return http_error(ErrorKind.invalid_data, message)
}

function http_is_token_char(ch: character) -> boolean {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    if code == 33 or code == 35 or code == 36 or code == 37 or code == 38 then { return true }
    if code == 39 or code == 42 or code == 43 or code == 45 or code == 46 then { return true }
    if code == 94 or code == 95 or code == 96 or code == 124 or code == 126 then { return true }
    return false
}

function http_valid_token(text: string) -> boolean {
    if text.length() == 0 then {
        return false
    }
    let mutable index = 0
    while index < text.length() {
        if not http_is_token_char(text[index]) then {
            return false
        }
        index += 1
    }
    return true
}

function http_valid_header_value(text: string) -> boolean {
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code == 9 then {
            index += 1
            continue
        }
        if code < 32 or code == 127 then {
            return false
        }
        index += 1
    }
    return true
}

function http_trim_ows(text: string) -> string {
    let mutable start = 0
    let mutable finish = text.length()
    while start < finish {
        let code = text[start] as integer
        if code == 32 or code == 9 then {
            start += 1
        } else {
            break
        }
    }
    while finish > start {
        let code = text[finish - 1] as integer
        if code == 32 or code == 9 then {
            finish -= 1
        } else {
            break
        }
    }
    return text[from start until finish]
}

function http_ascii_lower(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let code = ch as integer
        if code >= 65 and code <= 90 then {
            out.append_char((code + 32) as character)
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return out.to_string()
}

// ------------------------------------------------------------------ URLs

function http_parse_port(text: string) -> Result<integer, Error> {
    if text.length() == 0 or text.length() > 5 then {
        return Result.error(problem: http_input_error("http.parse_url: invalid port"))
    }
    let mutable value = 0
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: http_input_error("http.parse_url: invalid port"))
        }
        value = value * 10 + (code - 48)
        index += 1
    }
    if value < 1 or value > 65535 then {
        return Result.error(problem: http_input_error("http.parse_url: port is out of range"))
    }
    return Result.ok(value: value)
}

function http_parse_authority(text: string) -> Result<HostPort, Error> {
    if text.length() == 0 then {
        return Result.error(problem: http_input_error("http.parse_url: missing host"))
    }
    if strings.contains(text, "@") then {
        return Result.error(problem: http_input_error("http.parse_url: userinfo is not supported"))
    }
    if text[0] == '[' then {
        let close = strings.find(text, "]")
        let mutable close_index = -1
        when close is {
            Option.some(value: index) => { close_index = index }
            Option.none => {
                return Result.error(problem: http_input_error("http.parse_url: missing closing bracket for IPv6 host"))
            }
        }
        if close_index <= 1 then {
            return Result.error(problem: http_input_error("http.parse_url: empty IPv6 host"))
        }
        let host_text = text[from 1 until close_index]
        let parsed_ip = network.parse_ip(host_text)
        let mutable canonical = ""
        let mutable family_ok = false
        when parsed_ip is {
            Result.ok(value: ip) => {
                when ip.family is {
                    IpFamily.ipv6 => {
                        canonical = ip.text
                        family_ok = true
                    }
                    IpFamily.ipv4 => { family_ok = false }
                }
            }
            Result.error(problem: ignored) => { family_ok = false }
        }
        if not family_ok then {
            return Result.error(problem: http_input_error("http.parse_url: invalid IPv6 host"))
        }
        let mutable port = 0
        let after = close_index + 1
        if after < text.length() then {
            if text[after] != ':' then {
                return Result.error(problem: http_input_error("http.parse_url: unexpected text after IPv6 host"))
            }
            let port_text = text[from after + 1 until text.length()]
            let parsed_port = http_parse_port(port_text)
            when parsed_port is {
                Result.ok(value: value) => { port = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: HostPort(host: canonical, port: port))
    }
    let colon = strings.find(text, ":")
    let mutable host_text = text
    let mutable port = 0
    when colon is {
        Option.some(value: index) => {
            host_text = text[from 0 until index]
            let port_text = text[from index + 1 until text.length()]
            if strings.contains(port_text, ":") then {
                return Result.error(problem: http_input_error("http.parse_url: IPv6 hosts must be bracketed"))
            }
            let parsed_port = http_parse_port(port_text)
            when parsed_port is {
                Result.ok(value: value) => { port = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => { }
    }
    if host_text.length() == 0 then {
        return Result.error(problem: http_input_error("http.parse_url: empty host"))
    }
    let mutable index = 0
    while index < host_text.length() {
        let code = host_text[index] as integer
        if code <= 32 or code == 127 or code == 47 or code == 63 or code == 35 or code == 64 or code == 91 or code == 93 or code == 92 then {
            return Result.error(problem: http_input_error("http.parse_url: invalid character in host"))
        }
        index += 1
    }
    return Result.ok(value: HostPort(host: host_text, port: port))
}

function http_parse_url(text: string) -> Result<Url, Error> {
    if text.length() == 0 then {
        return Result.error(problem: http_input_error("http.parse_url: empty URL"))
    }
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code <= 32 or code == 127 then {
            return Result.error(problem: http_input_error("http.parse_url: URL contains whitespace or control characters"))
        }
        index += 1
    }
    let sep = strings.find(text, "://")
    let mutable sep_index = -1
    when sep is {
        Option.some(value: found) => { sep_index = found }
        Option.none => {
            return Result.error(problem: http_input_error("http.parse_url: URL needs a scheme followed by ://"))
        }
    }
    let scheme_raw = text[from 0 until sep_index]
    if scheme_raw.length() == 0 then {
        return Result.error(problem: http_input_error("http.parse_url: empty scheme"))
    }
    let first_code = scheme_raw[0] as integer
    let first_ok = (first_code >= 65 and first_code <= 90) or (first_code >= 97 and first_code <= 122)
    if not first_ok then {
        return Result.error(problem: http_input_error("http.parse_url: invalid scheme"))
    }
    index = 1
    while index < scheme_raw.length() {
        let code = scheme_raw[index] as integer
        let ok = (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 43 or code == 45 or code == 46
        if not ok then {
            return Result.error(problem: http_input_error("http.parse_url: invalid scheme"))
        }
        index += 1
    }
    let scheme = http_ascii_lower(scheme_raw)
    let after_scheme = sep_index + 3
    if after_scheme >= text.length() then {
        return Result.error(problem: http_input_error("http.parse_url: missing host"))
    }
    let rest = text[from after_scheme until text.length()]
    let mutable authority_end = rest.length()
    let mutable cursor = 0
    while cursor < rest.length() {
        let ch = rest[cursor]
        if ch == '/' or ch == '?' or ch == '#' then {
            authority_end = cursor
            break
        }
        cursor += 1
    }
    let mutable authority = rest[from 0 until authority_end]
    // Accept RFC 3986 userinfo (user:password@host) by stripping it before
    // host/port validation; the base Url record has no userinfo field (the
    // full net/url model lives in neturl/gurlx).
    when strings.last_index_char(authority, '@') is {
        Option.some(value: at_pos) => {
            authority = authority[from at_pos + 1 until authority.length()]
        }
        Option.none => { }
    }
    let parsed_authority = http_parse_authority(authority)
    let mutable host = ""
    let mutable port = 0
    when parsed_authority is {
        Result.ok(value: value) => {
            host = value.host
            port = value.port
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable remainder = rest[from authority_end until rest.length()]
    let mutable fragment = ""
    let hash_index = strings.find(remainder, "#")
    when hash_index is {
        Option.some(value: found) => {
            fragment = remainder[from found + 1 until remainder.length()]
            remainder = remainder[from 0 until found]
        }
        Option.none => { }
    }
    let mutable query = ""
    let question_index = strings.find(remainder, "?")
    when question_index is {
        Option.some(value: found) => {
            query = remainder[from found + 1 until remainder.length()]
            remainder = remainder[from 0 until found]
        }
        Option.none => { }
    }
    let mutable path = remainder
    if path.length() == 0 then {
        path = "/"
    } else if path[0] != '/' then {
        return Result.error(problem: http_input_error("http.parse_url: path must start with a slash"))
    }
    return Result.ok(value: Url(
        scheme: scheme,
        host: host,
        port: port,
        path: path,
        query: query,
        fragment: fragment))
}

function http_default_port(scheme: string) -> integer {
    if scheme == "http" then {
        return 80
    }
    if scheme == "https" then {
        return 443
    }
    return 0
}

function http_url_port(url: Url) -> integer {
    if url.port > 0 then {
        return url.port
    }
    return http_default_port(url.scheme)
}

function http_format_host(url: Url) -> string {
    if strings.contains(url.host, ":") then {
        return "[" + url.host + "]"
    }
    return url.host
}

function http_url_to_string(url: Url) -> string {
    let mutable out = new_string_builder()
    out.append(url.scheme)
    out.append("://")
    out.append(http_format_host(url))
    if url.port > 0 then {
        out.append(":")
        out.append(string(url.port))
    }
    if url.path.length() == 0 then {
        out.append("/")
    } else {
        out.append(url.path)
    }
    if url.query.length() > 0 then {
        out.append("?")
        out.append(url.query)
    }
    if url.fragment.length() > 0 then {
        out.append("#")
        out.append(url.fragment)
    }
    return out.to_string()
}

function http_url_host_header(url: Url) -> string {
    let mutable value = http_format_host(url)
    let default_port = http_default_port(url.scheme)
    if url.port > 0 and url.port != default_port then {
        value = value + ":" + string(url.port)
    }
    return value
}

function http_url_request_target(url: Url) -> string {
    let mutable target = url.path
    if target.length() == 0 then {
        target = "/"
    }
    if url.query.length() > 0 then {
        target = target + "?" + url.query
    }
    return target
}

// --------------------------------------------------------------- headers

function http_headers() -> HttpHeaders {
    let mutable items: [HttpHeader] = []
    return HttpHeaders(items: items)
}

function http_headers_add(headers: HttpHeaders, name: string, value: string) -> Result<HttpHeaders, Error> {
    if not http_valid_token(name) then {
        return Result.error(problem: http_input_error("http: invalid header name"))
    }
    if not http_valid_header_value(value) then {
        return Result.error(problem: http_input_error("http: invalid header value"))
    }
    let mutable items: [HttpHeader] = []
    let mutable index = 0
    while index < headers.items.length() {
        items.push(headers.items[index])
        index += 1
    }
    items.push(HttpHeader(name: name, value: value))
    return Result.ok(value: HttpHeaders(items: items))
}

function http_headers_set(headers: HttpHeaders, name: string, value: string) -> Result<HttpHeaders, Error> {
    if not http_valid_token(name) then {
        return Result.error(problem: http_input_error("http: invalid header name"))
    }
    let mutable items: [HttpHeader] = []
    let lower_name = http_ascii_lower(name)
    let mutable index = 0
    while index < headers.items.length() {
        let header = headers.items[index]
        if http_ascii_lower(header.name) != lower_name then {
            items.push(header)
        }
        index += 1
    }
    let filtered = HttpHeaders(items: items)
    return http_headers_add(filtered, name, value)
}

function http_headers_has(headers: HttpHeaders, name: string) -> boolean {
    let lower_name = http_ascii_lower(name)
    let mutable index = 0
    while index < headers.items.length() {
        if http_ascii_lower(headers.items[index].name) == lower_name then {
            return true
        }
        index += 1
    }
    return false
}

function http_headers_get_all(headers: HttpHeaders, name: string) -> [string] {
    let mutable values: [string] = []
    let lower_name = http_ascii_lower(name)
    let mutable index = 0
    while index < headers.items.length() {
        let header = headers.items[index]
        if http_ascii_lower(header.name) == lower_name then {
            values.push(header.value)
        }
        index += 1
    }
    return values
}

function http_headers_get(headers: HttpHeaders, name: string) -> Option<string> {
    let values = http_headers_get_all(headers, name)
    if values.length() == 0 then {
        return Option.none
    }
    return Option.some(value: values[0])
}

function http_headers_count(headers: HttpHeaders) -> integer {
    return headers.items.length()
}

function http_headers_clone(headers: HttpHeaders) -> HttpHeaders {
    let mutable items: [HttpHeader] = []
    let mutable index = 0
    while index < headers.items.length() {
        items.push(HttpHeader(name: headers.items[index].name, value: headers.items[index].value))
        index += 1
    }
    return HttpHeaders(items: items)
}

function http_headers_remove(headers: HttpHeaders, name: string) -> HttpHeaders {
    let lower_name = http_ascii_lower(name)
    let mutable items: [HttpHeader] = []
    let mutable index = 0
    while index < headers.items.length() {
        let header = headers.items[index]
        if http_ascii_lower(header.name) != lower_name then {
            items.push(header)
        }
        index += 1
    }
    return HttpHeaders(items: items)
}

function http_single_header(headers: HttpHeaders, name: string) -> Result<Option<string>, Error> {
    let values = http_headers_get_all(headers, name)
    if values.length() == 0 then {
        return Result.ok(value: Option.none)
    }
    if values.length() > 1 then {
        return Result.error(problem: http_data_error("http: duplicate header " + name))
    }
    return Result.ok(value: Option.some(value: values[0]))
}

function http_parse_hex_size(text: string) -> Result<integer, Error> {
    if text.length() == 0 or text.length() > 8 then {
        return Result.error(problem: http_data_error("http: invalid chunk size"))
    }
    let mutable value = 0
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        let mutable digit = -1
        if code >= 48 and code <= 57 then { digit = code - 48 }
        else if code >= 65 and code <= 70 then { digit = code - 65 + 10 }
        else if code >= 97 and code <= 102 then { digit = code - 97 + 10 }
        if digit < 0 then {
            return Result.error(problem: http_data_error("http: invalid chunk size"))
        }
        if value > 268435455 then {
            return Result.error(problem: http_data_error("http: chunk size is too large"))
        }
        value = value * 16 + digit
        index += 1
    }
    return Result.ok(value: value)
}

function http_chunk_size_from_line(line: string) -> Result<integer, Error> {
    let mutable size_part = line
    let semicolon = strings.find(line, ";")
    when semicolon is {
        Option.some(value: index) => {
            size_part = line[from 0 until index]
        }
        Option.none => { }
    }
    let trimmed = http_trim_ows(size_part)
    return http_parse_hex_size(trimmed)
}

function http_parse_headers(lines: [string], start: integer) -> Result<HttpHeaders, Error> {
    let mutable headers = http_headers()
    let mutable index = start
    while index < lines.length() {
        let line = lines[index]
        if line.length() == 0 then {
            return Result.error(problem: http_data_error("http: unexpected empty header line"))
        }
        let colon = strings.find(line, ":")
        let mutable colon_index = -1
        when colon is {
            Option.some(value: found) => { colon_index = found }
            Option.none => {
                return Result.error(problem: http_data_error("http: header line has no colon"))
            }
        }
        let name = line[from 0 until colon_index]
        if not http_valid_token(name) then {
            return Result.error(problem: http_data_error("http: invalid header name in message"))
        }
        let value = http_trim_ows(line[from colon_index + 1 until line.length()])
        if not http_valid_header_value(value) then {
            return Result.error(problem: http_data_error("http: invalid header value in message"))
        }
        let added = http_headers_add(headers, name, value)
        when added is {
            Result.ok(value: next) => { headers = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        index += 1
    }
    return Result.ok(value: headers)
}

function http_parse_content_length(text: string) -> Result<integer, Error> {
    let trimmed = http_trim_ows(text)
    if trimmed.length() == 0 then {
        return Result.error(problem: http_data_error("http: empty Content-Length"))
    }
    let mutable value = 0
    let mutable index = 0
    while index < trimmed.length() {
        let code = trimmed[index] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: http_data_error("http: invalid Content-Length"))
        }
        if value > 922337203685477580 then {
            return Result.error(problem: http_data_error("http: Content-Length is too large"))
        }
        value = value * 10 + (code - 48)
        index += 1
    }
    return Result.ok(value: value)
}

function http_body_framing(headers: HttpHeaders) -> Result<HttpFraming, Error> {
    let transfers = http_headers_get_all(headers, "Transfer-Encoding")
    let lengths = http_headers_get_all(headers, "Content-Length")
    if transfers.length() > 0 then {
        if lengths.length() > 0 then {
            return Result.error(problem: http_data_error("http: both Transfer-Encoding and Content-Length are present"))
        }
        if transfers.length() != 1 then {
            return Result.error(problem: http_data_error("http: multiple Transfer-Encoding headers are not supported"))
        }
        let encoding = http_ascii_lower(http_trim_ows(transfers[0]))
        if encoding != "chunked" then {
            return Result.error(problem: http_error(ErrorKind.unsupported, "http: unsupported Transfer-Encoding"))
        }
        return Result.ok(value: HttpFraming(kind: 2, length: 0))
    }
    if lengths.length() > 0 then {
        if lengths.length() != 1 then {
            return Result.error(problem: http_data_error("http: multiple Content-Length headers"))
        }
        let parsed = http_parse_content_length(lengths[0])
        when parsed is {
            Result.ok(value: length) => {
                return Result.ok(value: HttpFraming(kind: 1, length: length))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: HttpFraming(kind: 0, length: 0))
}

// ------------------------------------------------------- chunked decoding

function http_find_crlf_from(data: Bytes, position: integer) -> integer {
    let total = bytes.length(data)
    let mutable index = position
    while index + 1 < total {
        if bytes.at(data, index) == 13 and bytes.at(data, index + 1) == 10 then {
            return index
        }
        index += 1
    }
    return -1
}

function http_chunked_scan(data: Bytes, start: integer) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable position = start
    while true {
        let cr = http_find_crlf_from(data, position)
        if cr < 0 then {
            return Result.ok(value: -1)
        }
        let line_bytes = bytes.slice(data, position, cr)
        let line_result = bytes.to_string(line_bytes)
        let mutable line = ""
        when line_result is {
            Result.ok(value: text) => { line = text }
            Result.error(problem: ignored) => {
                return Result.error(problem: http_data_error("http: chunk size line is not valid text"))
            }
        }
        let size_result = http_chunk_size_from_line(line)
        let mutable chunk_size = 0
        when size_result is {
            Result.ok(value: size) => { chunk_size = size }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        position = cr + 2
        if chunk_size == 0 then {
            while true {
                let trailer_cr = http_find_crlf_from(data, position)
                if trailer_cr < 0 then {
                    return Result.ok(value: -1)
                }
                if trailer_cr == position then {
                    let end_position = position + 2
                    if end_position != total then {
                        return Result.error(problem: http_data_error("http: trailing data after chunked body"))
                    }
                    return Result.ok(value: end_position)
                }
                position = trailer_cr + 2
            }
        }
        if position + chunk_size + 2 > total then {
            return Result.ok(value: -1)
        }
        if bytes.at(data, position + chunk_size) != 13 or bytes.at(data, position + chunk_size + 1) != 10 then {
            return Result.error(problem: http_data_error("http: chunk data is not followed by CRLF"))
        }
        position += chunk_size + 2
    }
    return Result.ok(value: -1)
}

// Like http_chunked_scan but accepts trailing pipelined bytes after the
// terminating zero chunk and returns the end offset of the chunked body.
function http_chunked_scan_prefix(data: Bytes, start: integer) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable position = start
    while true {
        let cr = http_find_crlf_from(data, position)
        if cr < 0 then {
            return Result.ok(value: -1)
        }
        let line_bytes = bytes.slice(data, position, cr)
        let line_result = bytes.to_string(line_bytes)
        let mutable line = ""
        when line_result is {
            Result.ok(value: text) => { line = text }
            Result.error(problem: ignored) => {
                return Result.error(problem: http_data_error("http: chunk size line is not valid text"))
            }
        }
        let size_result = http_chunk_size_from_line(line)
        let mutable chunk_size = 0
        when size_result is {
            Result.ok(value: size) => { chunk_size = size }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        position = cr + 2
        if chunk_size == 0 then {
            while true {
                let trailer_cr = http_find_crlf_from(data, position)
                if trailer_cr < 0 then {
                    return Result.ok(value: -1)
                }
                if trailer_cr == position then {
                    return Result.ok(value: position + 2)
                }
                position = trailer_cr + 2
            }
        }
        if position + chunk_size + 2 > total then {
            return Result.ok(value: -1)
        }
        if bytes.at(data, position + chunk_size) != 13 or bytes.at(data, position + chunk_size + 1) != 10 then {
            return Result.error(problem: http_data_error("http: chunk data is not followed by CRLF"))
        }
        position += chunk_size + 2
    }
    return Result.ok(value: -1)
}

function http_decode_chunked(data: Bytes, start: integer) -> Result<Bytes, Error> {
    let total = bytes.length(data)
    let mutable position = start
    let out = bytes.new()
    while true {
        let cr = http_find_crlf_from(data, position)
        if cr < 0 then {
            return Result.error(problem: http_data_error("http: truncated chunked body"))
        }
        let line_bytes = bytes.slice(data, position, cr)
        let line_result = bytes.to_string(line_bytes)
        let mutable line = ""
        when line_result is {
            Result.ok(value: text) => { line = text }
            Result.error(problem: ignored) => {
                return Result.error(problem: http_data_error("http: chunk size line is not valid text"))
            }
        }
        let size_result = http_chunk_size_from_line(line)
        let mutable chunk_size = 0
        when size_result is {
            Result.ok(value: size) => { chunk_size = size }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        position = cr + 2
        if chunk_size == 0 then {
            return Result.ok(value: out)
        }
        if position + chunk_size + 2 > total then {
            return Result.error(problem: http_data_error("http: truncated chunk data"))
        }
        bytes.append_bytes(out, bytes.slice(data, position, position + chunk_size))
        position += chunk_size + 2
    }
    return Result.ok(value: out)
}

// --------------------------------------------------------- serialization

function http_reason_phrase(code: integer) -> string {
    if code == 200 then { return "OK" }
    if code == 201 then { return "Created" }
    if code == 202 then { return "Accepted" }
    if code == 204 then { return "No Content" }
    if code == 301 then { return "Moved Permanently" }
    if code == 302 then { return "Found" }
    if code == 304 then { return "Not Modified" }
    if code == 400 then { return "Bad Request" }
    if code == 401 then { return "Unauthorized" }
    if code == 403 then { return "Forbidden" }
    if code == 404 then { return "Not Found" }
    if code == 405 then { return "Method Not Allowed" }
    if code == 409 then { return "Conflict" }
    if code == 413 then { return "Payload Too Large" }
    if code == 500 then { return "Internal Server Error" }
    if code == 501 then { return "Not Implemented" }
    if code == 502 then { return "Bad Gateway" }
    if code == 503 then { return "Service Unavailable" }
    return "Status"
}

function http_validate_url_for_request(url: Url) -> Result<unit, Error> {
    if url.scheme.length() == 0 or url.host.length() == 0 then {
        return Result.error(problem: http_input_error("http: request URL is incomplete"))
    }
    let target = http_url_request_target(url)
    let mutable index = 0
    while index < target.length() {
        let code = target[index] as integer
        if code <= 32 or code == 127 then {
            return Result.error(problem: http_input_error("http: request target contains whitespace or control characters"))
        }
        index += 1
    }
    return Result.ok(value: ())
}

function http_validate_outgoing_headers(headers: HttpHeaders) -> Result<unit, Error> {
    let mutable index = 0
    while index < headers.items.length() {
        let header = headers.items[index]
        if not http_valid_token(header.name) then {
            return Result.error(problem: http_input_error("http: invalid outgoing header name"))
        }
        if not http_valid_header_value(header.value) then {
            return Result.error(problem: http_input_error("http: invalid outgoing header value"))
        }
        if http_ascii_lower(header.name) == "transfer-encoding" then {
            return Result.error(problem: http_error(ErrorKind.unsupported, "http: outgoing Transfer-Encoding is not supported"))
        }
        index += 1
    }
    return Result.ok(value: ())
}

function http_write_headers(mutable out: StringBuilder, headers: HttpHeaders) {
    let mutable index = 0
    while index < headers.items.length() {
        let header = headers.items[index]
        out.append(header.name)
        out.append(": ")
        out.append(header.value)
        out.append("\r\n")
        index += 1
    }
}

function http_serialize_request(request: HttpRequest, keep_alive: boolean = false) -> Result<Bytes, Error> {
    if not http_valid_token(request.method) then {
        return Result.error(problem: http_input_error("http: invalid request method"))
    }
    let valid_url = http_validate_url_for_request(request.url)
    when valid_url is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let valid_headers = http_validate_outgoing_headers(request.headers)
    when valid_headers is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable headers = request.headers
    if not http_headers_has(headers, "Host") then {
        let added = http_headers_add(headers, "Host", http_url_host_header(request.url))
        when added is {
            Result.ok(value: next) => { headers = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if not http_headers_has(headers, "Connection") then {
        let mutable connection_value = "close"
        if keep_alive then { connection_value = "keep-alive" }
        let added = http_headers_add(headers, "Connection", connection_value)
        when added is {
            Result.ok(value: next) => { headers = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if not http_headers_has(headers, "Content-Length") then {
        let added = http_headers_add(headers, "Content-Length", string(bytes.length(request.body)))
        when added is {
            Result.ok(value: next) => { headers = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable out = new_string_builder()
    out.append(request.method)
    out.append(" ")
    out.append(http_url_request_target(request.url))
    out.append(" HTTP/1.1\r\n")
    http_write_headers(out, headers)
    out.append("\r\n")
    let result = bytes.from_string(out.to_string())
    bytes.append_bytes(result, request.body)
    return Result.ok(value: result)
}

function http_serialize_response(response: HttpResponse, keep_alive: boolean = false, omit_body: boolean = false) -> Result<Bytes, Error> {
    if response.status_code < 100 or response.status_code > 599 then {
        return Result.error(problem: http_input_error("http: invalid response status code"))
    }
    let valid_headers = http_validate_outgoing_headers(response.headers)
    when valid_headers is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable reason = response.reason
    if reason.length() == 0 then {
        reason = http_reason_phrase(response.status_code)
    }
    if not http_valid_header_value(reason) then {
        return Result.error(problem: http_input_error("http: invalid response reason phrase"))
    }
    let mutable headers = response.headers
    if not http_headers_has(headers, "Connection") then {
        let mutable connection_value = "close"
        if keep_alive then { connection_value = "keep-alive" }
        let added = http_headers_add(headers, "Connection", connection_value)
        when added is {
            Result.ok(value: next) => { headers = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if not http_headers_has(headers, "Content-Length") then {
        let added = http_headers_add(headers, "Content-Length", string(bytes.length(response.body)))
        when added is {
            Result.ok(value: next) => { headers = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable out = new_string_builder()
    out.append("HTTP/1.1 ")
    out.append(string(response.status_code))
    out.append(" ")
    out.append(reason)
    out.append("\r\n")
    http_write_headers(out, headers)
    out.append("\r\n")
    let result = bytes.from_string(out.to_string())
    if not omit_body then {
        bytes.append_bytes(result, response.body)
    }
    return Result.ok(value: result)
}

// ------------------------------------------------------------ parsing

function http_parse_header_section(data: Bytes) -> Result<string, Error> {
    let delimiter = bytes.from_string("\r\n\r\n")
    let found = bytes.find(data, delimiter)
    let mutable header_end = -1
    when found is {
        Option.some(value: index) => { header_end = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: message headers are missing the CRLF terminator"))
        }
    }
    let header_bytes = bytes.slice(data, 0, header_end)
    let converted = bytes.to_string(header_bytes)
    when converted is {
        Result.ok(value: text) => {
            let mutable index = 0
            while index < text.length() {
                let ch = text[index]
                if ch == '\r' then {
                    if index + 1 >= text.length() or text[index + 1] != '\n' then {
                        return Result.error(problem: http_data_error("http: bare carriage return in headers"))
                    }
                    index += 2
                    continue
                }
                if ch == '\n' then {
                    return Result.error(problem: http_data_error("http: bare line feed in headers"))
                }
                if (ch as integer) == 0 then {
                    return Result.error(problem: http_data_error("http: NUL byte in headers"))
                }
                index += 1
            }
            return Result.ok(value: text + "\r\n\r\n")
        }
        Result.error(problem: ignored) => {
            return Result.error(problem: http_data_error("http: headers are not valid UTF-8"))
        }
    }
}

function http_split_header_lines(header_text: string) -> Result<([string], integer), Error> {
    let delimiter = bytes.from_string("\r\n\r\n")
    let bytes_text = bytes.from_string(header_text)
    let found = bytes.find(bytes_text, delimiter)
    let mutable header_end = -1
    when found is {
        Option.some(value: index) => { header_end = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: missing header terminator"))
        }
    }
    let header_part = header_text[from 0 until header_end]
    if strings.contains(header_part, "\r\n\r\n") then {
        return Result.error(problem: http_data_error("http: malformed header block"))
    }
    let lines = strings.split(header_part, "\r\n")
    return Result.ok(value: (lines, header_end + 4))
}

function http_parse_request(data: Bytes) -> Result<HttpRequest, Error> {
    let header_result = http_parse_header_section(data)
    let mutable header_text = ""
    when header_result is {
        Result.ok(value: text) => { header_text = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let lines_result = http_split_header_lines(header_text)
    let mutable lines: [string] = []
    let mutable body_start = 0
    when lines_result is {
        Result.ok(value: pair) => {
            let (line_list, start_index) = pair
            lines = line_list
            body_start = start_index
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if lines.length() == 0 then {
        return Result.error(problem: http_data_error("http: empty request"))
    }
    let request_line = lines[0]
    let first_space = strings.find(request_line, " ")
    let mutable first_index = -1
    when first_space is {
        Option.some(value: index) => { first_index = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: malformed request line"))
        }
    }
    let method = request_line[from 0 until first_index]
    if not http_valid_token(method) then {
        return Result.error(problem: http_data_error("http: invalid request method"))
    }
    let rest = request_line[from first_index + 1 until request_line.length()]
    let second_space = strings.find(rest, " ")
    let mutable second_index = -1
    when second_space is {
        Option.some(value: index) => { second_index = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: malformed request line"))
        }
    }
    let target = rest[from 0 until second_index]
    let version = rest[from second_index + 1 until rest.length()]
    if version != "HTTP/1.1" and version != "HTTP/1.0" then {
        return Result.error(problem: http_data_error("http: unsupported HTTP version"))
    }
    if target.length() == 0 or target[0] != '/' then {
        return Result.error(problem: http_data_error("http: request target must be an absolute path"))
    }
    let mutable path = target
    let mutable query = ""
    let question = strings.find(target, "?")
    when question is {
        Option.some(value: index) => {
            path = target[from 0 until index]
            query = target[from index + 1 until target.length()]
        }
        Option.none => { }
    }
    let headers_result = http_parse_headers(lines, 1)
    let mutable headers = http_headers()
    when headers_result is {
        Result.ok(value: value) => { headers = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let host_header = http_single_header(headers, "Host")
    let mutable host_value = ""
    let mutable has_host = false
    when host_header is {
        Result.ok(value: maybe) => {
            when maybe is {
                Option.some(value: text) => {
                    host_value = text
                    has_host = true
                }
                Option.none => { }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not has_host then {
        return Result.error(problem: http_data_error("http: request is missing the Host header"))
    }
    let authority_result = http_parse_authority(host_value)
    let mutable host = ""
    let mutable port = 0
    when authority_result is {
        Result.ok(value: value) => {
            host = value.host
            port = value.port
        }
        Result.error(problem: e) => {
            return Result.error(problem: http_data_error("http: invalid Host header: " + e.message))
        }
    }
    let framing_result = http_body_framing(headers)
    let mutable framing = HttpFraming(kind: 0, length: 0)
    when framing_result is {
        Result.ok(value: value) => { framing = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let total = bytes.length(data)
    let mutable body = bytes.new()
    if framing.kind == 1 then {
        if body_start + framing.length > total then {
            return Result.error(problem: http_data_error("http: truncated request body"))
        }
        if body_start + framing.length != total then {
            return Result.error(problem: http_data_error("http: trailing data after request body"))
        }
        body = bytes.slice(data, body_start, body_start + framing.length)
    } else if framing.kind == 2 then {
        let scan = http_chunked_scan(data, body_start)
        when scan is {
            Result.ok(value: end_position) => {
                if end_position < 0 then {
                    return Result.error(problem: http_data_error("http: truncated chunked request body"))
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let decoded = http_decode_chunked(data, body_start)
        when decoded is {
            Result.ok(value: value) => { body = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        if body_start != total then {
            return Result.error(problem: http_data_error("http: request body has no framing header"))
        }
    }
    let url = Url(scheme: "http", host: host, port: port, path: path, query: query, fragment: "")
    return Result.ok(value: HttpRequest(method: method, url: url, headers: headers, body: body))
}

function http_parse_response(data: Bytes, suppress_body: boolean = false) -> Result<HttpResponse, Error> {
    let header_result = http_parse_header_section(data)
    let mutable header_text = ""
    when header_result is {
        Result.ok(value: text) => { header_text = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let lines_result = http_split_header_lines(header_text)
    let mutable lines: [string] = []
    let mutable body_start = 0
    when lines_result is {
        Result.ok(value: pair) => {
            let (line_list, start_index) = pair
            lines = line_list
            body_start = start_index
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if lines.length() == 0 then {
        return Result.error(problem: http_data_error("http: empty response"))
    }
    let status_line = lines[0]
    let first_space = strings.find(status_line, " ")
    let mutable first_index = -1
    when first_space is {
        Option.some(value: index) => { first_index = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: malformed status line"))
        }
    }
    let version = status_line[from 0 until first_index]
    if version != "HTTP/1.1" and version != "HTTP/1.0" then {
        return Result.error(problem: http_data_error("http: unsupported HTTP version"))
    }
    let rest = status_line[from first_index + 1 until status_line.length()]
    let second_space = strings.find(rest, " ")
    let mutable second_index = -1
    when second_space is {
        Option.some(value: index) => { second_index = index }
        Option.none => {
            second_index = rest.length()
        }
    }
    let code_text = rest[from 0 until second_index]
    if code_text.length() != 3 then {
        return Result.error(problem: http_data_error("http: malformed status code"))
    }
    let mutable status_code = 0
    let mutable index = 0
    while index < 3 {
        let code = code_text[index] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: http_data_error("http: invalid status code"))
        }
        status_code = status_code * 10 + (code - 48)
        index += 1
    }
    if status_code < 100 or status_code > 599 then {
        return Result.error(problem: http_data_error("http: status code is out of range"))
    }
    let mutable reason = ""
    if second_index < rest.length() then {
        reason = rest[from second_index + 1 until rest.length()]
    }
    if not http_valid_header_value(reason) then {
        return Result.error(problem: http_data_error("http: invalid reason phrase"))
    }
    let headers_result = http_parse_headers(lines, 1)
    let mutable headers = http_headers()
    when headers_result is {
        Result.ok(value: value) => { headers = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let framing_result = http_body_framing(headers)
    let mutable framing = HttpFraming(kind: 0, length: 0)
    when framing_result is {
        Result.ok(value: value) => { framing = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let total = bytes.length(data)
    let mutable body = bytes.new()
    if suppress_body then {
        if total != body_start then {
            return Result.error(problem: http_data_error("http: trailing data after response headers"))
        }
    } else if framing.kind == 1 then {
        if body_start + framing.length > total then {
            return Result.error(problem: http_data_error("http: truncated response body"))
        }
        if body_start + framing.length != total then {
            return Result.error(problem: http_data_error("http: trailing data after response body"))
        }
        body = bytes.slice(data, body_start, body_start + framing.length)
    } else if framing.kind == 2 then {
        let scan = http_chunked_scan(data, body_start)
        when scan is {
            Result.ok(value: end_position) => {
                if end_position < 0 then {
                    return Result.error(problem: http_data_error("http: truncated chunked response body"))
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let decoded = http_decode_chunked(data, body_start)
        when decoded is {
            Result.ok(value: value) => { body = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        body = bytes.slice(data, body_start, total)
    }
    return Result.ok(value: HttpResponse(
        status_code: status_code,
        reason: reason,
        headers: headers,
        body: body))
}

// ------------------------------------------------------------- streaming

function http_read_until_header_end(stream: TcpStream, max_header_bytes: integer) -> Result<Bytes, Error> {
    let buffer = bytes.new()
    let delimiter = bytes.from_string("\r\n\r\n")
    while true {
        let found = bytes.find(buffer, delimiter)
        let mutable complete = false
        when found is {
            Option.some(value: index) => {
                if index + 4 > max_header_bytes then {
                    return Result.error(problem: http_data_error("http: headers exceed the size limit"))
                }
                complete = true
            }
            Option.none => { }
        }
        if complete then {
            return Result.ok(value: buffer)
        }
        if bytes.length(buffer) > max_header_bytes then {
            return Result.error(problem: http_data_error("http: headers exceed the size limit"))
        }
        let chunk = network.stream_read(stream, 4096)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: http_data_error("http: connection closed before headers were complete"))
                }
                bytes.append_bytes(buffer, data)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: buffer)
}

function http_inspect_headers(buffer: Bytes, header_end: integer) -> Result<HttpHeaders, Error> {
    let header_bytes = bytes.slice(buffer, 0, header_end)
    let text_result = bytes.to_string(header_bytes)
    let mutable text = ""
    when text_result is {
        Result.ok(value: value) => { text = value }
        Result.error(problem: ignored) => {
            return Result.error(problem: http_data_error("http: headers are not valid UTF-8"))
        }
    }
    let lines = strings.split(text, "\r\n")
    if lines.length() == 0 then {
        return Result.error(problem: http_data_error("http: empty header block"))
    }
    return http_parse_headers(lines, 1)
}

function http_read_request_from_stream(stream: TcpStream, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<HttpRequest, Error> {
    if max_header_bytes <= 0 or max_body_bytes < 0 then {
        return Result.error(problem: http_input_error("http.read_request: size limits must not be negative"))
    }
    let buffer_result = http_read_until_header_end(stream, max_header_bytes)
    let buffer = bytes.new()
    when buffer_result is {
        Result.ok(value: value) => { bytes.append_bytes(buffer, value) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let delimiter = bytes.from_string("\r\n\r\n")
    let found = bytes.find(buffer, delimiter)
    let mutable header_end = 0
    when found is {
        Option.some(value: index) => { header_end = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: missing header terminator"))
        }
    }
    let headers_result = http_inspect_headers(buffer, header_end)
    let mutable headers = http_headers()
    when headers_result is {
        Result.ok(value: value) => { headers = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let framing_result = http_body_framing(headers)
    let mutable framing = HttpFraming(kind: 0, length: 0)
    when framing_result is {
        Result.ok(value: value) => { framing = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let body_start = header_end + 4
    if framing.kind == 0 then {
        if bytes.length(buffer) != body_start then {
            return Result.error(problem: http_data_error("http: request body has no framing header"))
        }
    } else if framing.kind == 1 then {
        if framing.length > max_body_bytes then {
            return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_request: body exceeds max_body_bytes"))
        }
        let needed = body_start + framing.length
        while bytes.length(buffer) < needed {
            let chunk = network.stream_read(stream, 8192)
            when chunk is {
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        return Result.error(problem: http_data_error("http: connection closed before request body was complete"))
                    }
                    bytes.append_bytes(buffer, data)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        if bytes.length(buffer) != needed then {
            return Result.error(problem: http_data_error("http: trailing data after request body"))
        }
    } else {
        let mutable complete = false
        while not complete {
            let scan = http_chunked_scan(buffer, body_start)
            when scan is {
                Result.ok(value: end_position) => {
                    if end_position >= 0 then {
                        complete = true
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if not complete then {
                if bytes.length(buffer) > max_header_bytes + max_body_bytes + 65536 then {
                    return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_request: chunked body exceeds limits"))
                }
                let chunk = network.stream_read(stream, 8192)
                when chunk is {
                    Result.ok(value: data) => {
                        if bytes.length(data) == 0 then {
                            return Result.error(problem: http_data_error("http: connection closed before chunked request was complete"))
                        }
                        bytes.append_bytes(buffer, data)
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
    }
    return http_parse_request(bytes.slice(buffer, 0, bytes.length(buffer)))
}

function http_read_response_from_stream(stream: TcpStream, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<HttpResponse, Error> {
    if max_header_bytes <= 0 or max_body_bytes < 0 then {
        return Result.error(problem: http_input_error("http.read_response: size limits must not be negative"))
    }
    let buffer_result = http_read_until_header_end(stream, max_header_bytes)
    let buffer = bytes.new()
    when buffer_result is {
        Result.ok(value: value) => { bytes.append_bytes(buffer, value) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let delimiter = bytes.from_string("\r\n\r\n")
    let found = bytes.find(buffer, delimiter)
    let mutable header_end = 0
    when found is {
        Option.some(value: index) => { header_end = index }
        Option.none => {
            return Result.error(problem: http_data_error("http: missing header terminator"))
        }
    }
    let headers_result = http_inspect_headers(buffer, header_end)
    let mutable headers = http_headers()
    when headers_result is {
        Result.ok(value: value) => { headers = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let framing_result = http_body_framing(headers)
    let mutable framing = HttpFraming(kind: 0, length: 0)
    when framing_result is {
        Result.ok(value: value) => { framing = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let body_start = header_end + 4
    let mutable end_position = -1
    if framing.kind == 0 then {
        while true {
            let chunk = network.stream_read(stream, 8192)
            let mutable closed = false
            when chunk is {
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        closed = true
                    } else {
                        bytes.append_bytes(buffer, data)
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if closed then {
                break
            }
            if bytes.length(buffer) - body_start > max_body_bytes then {
                return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: body exceeds max_body_bytes"))
            }
        }
        end_position = bytes.length(buffer)
    } else if framing.kind == 1 then {
        if framing.length > max_body_bytes then {
            return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: body exceeds max_body_bytes"))
        }
        end_position = body_start + framing.length
        while bytes.length(buffer) < end_position {
            let chunk = network.stream_read(stream, 8192)
            when chunk is {
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        return Result.error(problem: http_data_error("http: connection closed before response body was complete"))
                    }
                    bytes.append_bytes(buffer, data)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        if bytes.length(buffer) != end_position then {
            return Result.error(problem: http_data_error("http: trailing data after response body"))
        }
    } else {
        let mutable complete = false
        while not complete {
            let scan = http_chunked_scan(buffer, body_start)
            when scan is {
                Result.ok(value: end) => {
                    if end >= 0 then {
                        end_position = end
                        complete = true
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if not complete then {
                if bytes.length(buffer) > max_header_bytes + max_body_bytes + 65536 then {
                    return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: chunked body exceeds limits"))
                }
                let chunk = network.stream_read(stream, 8192)
                when chunk is {
                    Result.ok(value: data) => {
                        if bytes.length(data) == 0 then {
                            return Result.error(problem: http_data_error("http: connection closed before chunked response was complete"))
                        }
                        bytes.append_bytes(buffer, data)
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
    }
    return http_parse_response(bytes.slice(buffer, 0, end_position))
}

function http_write_request(stream: TcpStream, request: HttpRequest, keep_alive: boolean = false) -> Result<unit, Error> {
    let serialized = http_serialize_request(request, keep_alive)
    let mutable data = bytes.new()
    when serialized is {
        Result.ok(value: value) => { data = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let written = network.stream_write_all(stream, data)
    when written is {
        Result.ok(value: ignored) => {
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function http_write_response(stream: TcpStream, response: HttpResponse, keep_alive: boolean = false, omit_body: boolean = false) -> Result<unit, Error> {
    let serialized = http_serialize_response(response, keep_alive, omit_body)
    let mutable data = bytes.new()
    when serialized is {
        Result.ok(value: value) => { data = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let written = network.stream_write_all(stream, data)
    when written is {
        Result.ok(value: ignored) => {
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function http_read_response(stream: TcpStream, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<HttpResponse, Error> {
    return http_read_response_from_stream(stream, max_header_bytes, max_body_bytes)
}

function http_read_request(stream: TcpStream, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<HttpRequest, Error> {
    return http_read_request_from_stream(stream, max_header_bytes, max_body_bytes)
}

// --------------------------------------------- persistent connections

function http_stream_reader_new(stream: TcpStream, buffered: Bytes = bytes.new()) -> HttpStreamReader {
    return HttpStreamReader(stream: stream, buffer: bytes.copy(buffered))
}

function http_stream_reader_pending(reader: HttpStreamReader) -> Bytes {
    return bytes.copy(reader.buffer)
}

function http_stream_reader_consume(mutable reader: HttpStreamReader, count: integer) {
    let total = bytes.length(reader.buffer)
    if count <= 0 then { return }
    if count >= total then {
        bytes.clear(reader.buffer)
        return
    }
    let rest = bytes.slice(reader.buffer, count, total)
    bytes.clear(reader.buffer)
    bytes.append_bytes(reader.buffer, rest)
}

function http_stream_reader_fill(mutable reader: HttpStreamReader) -> Result<integer, Error> {
    let chunk = network.stream_read(reader.stream, 8192)
    when chunk is {
        Result.ok(value: data) => {
            if bytes.length(data) == 0 then { return Result.ok(value: 0) }
            bytes.append_bytes(reader.buffer, data)
            return Result.ok(value: bytes.length(data))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function http_stream_reader_header_end(reader: HttpStreamReader) -> integer {
    let delimiter = bytes.from_string("\r\n\r\n")
    when bytes.find(reader.buffer, delimiter) is {
        Option.some(value: index) => { return index }
        Option.none => { return -1 }
    }
    return -1
}

// Scans the header block to obtain the response status code.
function http_head_status_code(header_text: string) -> Result<integer, Error> {
    let line_end = strings.find(header_text, "\r\n")
    let mutable status_line = header_text
    when line_end is {
        Option.some(value: index) => { status_line = header_text[from 0 until index] }
        Option.none => { }
    }
    let first_space = strings.find(status_line, " ")
    let mutable first_index = -1
    when first_space is {
        Option.some(value: index) => { first_index = index }
        Option.none => { return Result.error(problem: http_data_error("http: malformed status line")) }
    }
    let version = status_line[from 0 until first_index]
    if version != "HTTP/1.1" and version != "HTTP/1.0" then {
        return Result.error(problem: http_data_error("http: unsupported HTTP version"))
    }
    let rest = status_line[from first_index + 1 until status_line.length()]
    if rest.length() < 3 then {
        return Result.error(problem: http_data_error("http: malformed status code"))
    }
    let mutable code = 0
    let mutable i = 0
    while i < 3 {
        let digit = rest[i] as integer
        if digit < 48 or digit > 57 then {
            return Result.error(problem: http_data_error("http: invalid status code"))
        }
        code = code * 10 + (digit - 48)
        i += 1
    }
    if code < 100 or code > 599 then {
        return Result.error(problem: http_data_error("http: status code is out of range"))
    }
    if rest.length() > 3 and rest[3] != ' ' then {
        return Result.error(problem: http_data_error("http: malformed status line"))
    }
    return Result.ok(value: code)
}

// Reads one request from a persistent connection, preserving any pipelined
// bytes that follow it in the reader buffer.
function http_stream_reader_read_request(mutable reader: HttpStreamReader, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<HttpRequest, Error> {
    if max_header_bytes <= 0 or max_body_bytes < 0 then {
        return Result.error(problem: http_input_error("http.read_request: size limits must not be negative"))
    }
    while true {
        let total = bytes.length(reader.buffer)
        let header_end = http_stream_reader_header_end(reader)
        if header_end >= 0 then {
            if header_end + 4 > max_header_bytes then {
                return Result.error(problem: http_data_error("http: headers exceed the size limit"))
            }
            let headers_result = http_inspect_headers(reader.buffer, header_end)
            let mutable headers = http_headers()
            when headers_result is {
                Result.ok(value: value) => { headers = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let framing_result = http_body_framing(headers)
            let mutable framing = HttpFraming(kind: 0, length: 0)
            when framing_result is {
                Result.ok(value: value) => { framing = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let body_start = header_end + 4
            let mutable needed = -1
            if framing.kind == 0 then {
                needed = body_start
            } else if framing.kind == 1 then {
                if framing.length > max_body_bytes then {
                    return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_request: body exceeds max_body_bytes"))
                }
                let full = body_start + framing.length
                if total >= full then { needed = full }
            } else {
                if total > max_header_bytes + max_body_bytes + 65536 then {
                    return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_request: chunked body exceeds limits"))
                }
                let scan = http_chunked_scan_prefix(reader.buffer, body_start)
                when scan is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: end_position) => {
                        if end_position >= 0 then {
                            if end_position - body_start > max_body_bytes + 65536 then {
                                return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_request: chunked body exceeds limits"))
                            }
                            needed = end_position
                        }
                    }
                }
            }
            if needed >= 0 then {
                let message = bytes.slice(reader.buffer, 0, needed)
                let parsed = http_parse_request(message)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
                http_stream_reader_consume(reader, needed)
                return parsed
            }
        } else if total > max_header_bytes then {
            return Result.error(problem: http_data_error("http: headers exceed the size limit"))
        }
        let filled = http_stream_reader_fill(reader)
        when filled is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: count) => {
                if count == 0 then {
                    if bytes.length(reader.buffer) == 0 then {
                        return Result.error(problem: http_data_error("http: connection closed before headers were complete"))
                    }
                    return Result.error(problem: http_data_error("http: unexpected EOF reading request"))
                }
            }
        }
    }
    return Result.error(problem: http_data_error("http: request read failed"))
}

// Reads one response from a persistent connection.  head_only is set for
// responses to HEAD requests; 1xx/204/304 responses never carry a body.
// Preserves pipelined bytes after the response in the reader buffer.
function http_stream_reader_read_response(mutable reader: HttpStreamReader, head_only: boolean = false, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<HttpResponse, Error> {
    if max_header_bytes <= 0 or max_body_bytes < 0 then {
        return Result.error(problem: http_input_error("http.read_response: size limits must not be negative"))
    }
    while true {
        let total = bytes.length(reader.buffer)
        let header_end = http_stream_reader_header_end(reader)
        if header_end >= 0 then {
            if header_end + 4 > max_header_bytes then {
                return Result.error(problem: http_data_error("http: headers exceed the size limit"))
            }
            let header_section = bytes.slice(reader.buffer, 0, header_end)
            let mutable header_text = ""
            when bytes.to_string(header_section) is {
                Result.ok(value: text) => { header_text = text }
                Result.error(problem: e) => { return Result.error(problem: http_data_error("http: headers are not valid UTF-8")) }
            }
            let status_result = http_head_status_code(header_text)
            let mutable status_code = 0
            when status_result is {
                Result.ok(value: value) => { status_code = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            // Skip interim 1xx responses (except 101 Switching Protocols).
            if status_code >= 100 and status_code < 200 and status_code != 101 then {
                http_stream_reader_consume(reader, header_end + 4)
                continue
            }
            let headers_result = http_inspect_headers(reader.buffer, header_end)
            let mutable headers = http_headers()
            when headers_result is {
                Result.ok(value: value) => { headers = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let framing_result = http_body_framing(headers)
            let mutable framing = HttpFraming(kind: 0, length: 0)
            when framing_result is {
                Result.ok(value: value) => { framing = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let bodyless = head_only or status_code == 204 or status_code == 304 or (status_code >= 100 and status_code < 200)
            let body_start = header_end + 4
            let mutable needed = -1
            if bodyless then {
                needed = body_start
            } else if framing.kind == 0 then {
                // Close-delimited body: read until the peer closes the stream.
                let mutable closed = false
                while not closed {
                    let filled = http_stream_reader_fill(reader)
                    when filled is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: count) => { if count == 0 then { closed = true } }
                    }
                    if bytes.length(reader.buffer) - body_start > max_body_bytes then {
                        return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: body exceeds max_body_bytes"))
                    }
                }
                needed = bytes.length(reader.buffer)
            } else if framing.kind == 1 then {
                if framing.length > max_body_bytes then {
                    return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: body exceeds max_body_bytes"))
                }
                let full = body_start + framing.length
                if total >= full then { needed = full }
            } else {
                if total > max_header_bytes + max_body_bytes + 65536 then {
                    return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: chunked body exceeds limits"))
                }
                let scan = http_chunked_scan_prefix(reader.buffer, body_start)
                when scan is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: end_position) => {
                        if end_position >= 0 then {
                            if end_position - body_start > max_body_bytes + 65536 then {
                                return Result.error(problem: http_error(ErrorKind.out_of_range, "http.read_response: chunked body exceeds limits"))
                            }
                            needed = end_position
                        }
                    }
                }
            }
            if needed >= 0 then {
                let message = bytes.slice(reader.buffer, 0, needed)
                let parsed = http_parse_response(message, bodyless)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
                http_stream_reader_consume(reader, needed)
                return parsed
            }
        } else if total > max_header_bytes then {
            return Result.error(problem: http_data_error("http: headers exceed the size limit"))
        }
        let filled = http_stream_reader_fill(reader)
        when filled is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: count) => {
                if count == 0 then {
                    if bytes.length(reader.buffer) == 0 then {
                        return Result.error(problem: http_data_error("http: connection closed before headers were complete"))
                    }
                    return Result.error(problem: http_data_error("http: unexpected EOF reading response"))
                }
            }
        }
    }
    return Result.error(problem: http_data_error("http: response read failed"))
}

function http_connection_header_has_token(headers: HttpHeaders, token: string) -> boolean {
    let values = http_headers_get_all(headers, "Connection")
    let wanted = http_ascii_lower(token)
    let mutable i = 0
    while i < values.length() {
        let parts = strings.split(values[i], ",")
        let mutable j = 0
        while j < parts.length() {
            let item = http_ascii_lower(http_trim_ows(parts[j]))
            if item == wanted then { return true }
            j += 1
        }
        i += 1
    }
    return false
}

// RFC 9112 persistent-connection rules for received requests.
function http_request_keep_alive(request: HttpRequest, request_version: string = "HTTP/1.1") -> boolean {
    if http_connection_header_has_token(request.headers, "close") then { return false }
    if request_version == "HTTP/1.0" then {
        return http_connection_header_has_token(request.headers, "keep-alive")
    }
    return true
}

// Persistent-connection rules for responses (204/304 and HEAD responses may
// stay persistent even with a Content-Length header).  request_version is the
// HTTP version of the request this response answers.
function http_response_keep_alive(response: HttpResponse, request_method: string = "GET", request_version: string = "HTTP/1.1") -> boolean {
    let bodyless = request_method == "HEAD" or response.status_code == 204 or response.status_code == 304 or
        (response.status_code >= 100 and response.status_code < 200)
    if http_connection_header_has_token(response.headers, "close") then { return false }
    if not bodyless then {
        if not http_headers_has(response.headers, "Content-Length") and not http_headers_has(response.headers, "Transfer-Encoding") then {
            return false
        }
    }
    if request_version == "HTTP/1.0" then {
        return http_connection_header_has_token(response.headers, "keep-alive")
    }
    return true
}

function http_send_on_stream(stream: TcpStream, request: HttpRequest) -> Result<HttpResponse, Error> {
    let written = http_write_request(stream, request)
    when written is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let shutdown_result = network.stream_shutdown_write(stream)
    when shutdown_result is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return http_read_response(stream)
}

// --------------------------------------------------------------- client

function http_request(request: HttpRequest, timeout_ms: integer = 30000) -> Result<HttpResponse, Error> {
    if timeout_ms < 0 then {
        return Result.error(problem: http_input_error("http.request: timeout_ms must not be negative"))
    }
    if request.url.scheme != "http" then {
        return Result.error(problem: http_error(ErrorKind.unsupported, "http.request: only http URLs are supported; TLS is not in this module"))
    }
    let port = http_url_port(request.url)
    let resolved = network.resolve(request.url.host, port)
    let mutable addresses: [SocketAddress] = []
    when resolved is {
        Result.ok(value: values) => { addresses = values }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if addresses.length() == 0 then {
        return Result.error(problem: http_error(ErrorKind.not_found, "http.request: host resolved to no addresses"))
    }
    let mutable stream = TcpStream(handle: 0)
    let mutable connected = false
    let mutable last_error = http_error(ErrorKind.io_failure, "http.request: no connection attempt succeeded")
    let mutable index = 0
    while index < addresses.length() and not connected {
        let attempt = network.tcp_connect(addresses[index])
        when attempt is {
            Result.ok(value: value) => {
                stream = value
                connected = true
            }
            Result.error(problem: e) => { last_error = e }
        }
        index += 1
    }
    if not connected then {
        return Result.error(problem: last_error)
    }
    let timeout_result = network.stream_set_timeout(stream, timeout_ms)
    when timeout_result is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    let outcome = http_send_on_stream(stream, request)
    let closed = network.stream_close(stream)
    when outcome is {
        Result.ok(value: response) => {
            when closed is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            return Result.ok(value: response)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function http_get(url_text: string, timeout_ms: integer = 30000) -> Result<HttpResponse, Error> {
    let parsed = http_parse_url(url_text)
    let mutable url = Url(scheme: "http", host: "", port: 0, path: "/", query: "", fragment: "")
    when parsed is {
        Result.ok(value: value) => { url = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let request = HttpRequest(method: "GET", url: url, headers: http_headers(), body: bytes.new())
    return http_request(request, timeout_ms)
}

function http_post(url_text: string, body: Bytes, timeout_ms: integer = 30000) -> Result<HttpResponse, Error> {
    let parsed = http_parse_url(url_text)
    let mutable url = Url(scheme: "http", host: "", port: 0, path: "/", query: "", fragment: "")
    when parsed is {
        Result.ok(value: value) => { url = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let request = HttpRequest(method: "POST", url: url, headers: http_headers(), body: body)
    return http_request(request, timeout_ms)
}

// Percent-encoding helpers and URL query parsing.  These functions complement
// http.parse_url with the escaping operations commonly needed when building
// requests and parsing form/query data.

function http_hex_value(code: integer) -> integer {
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    return -1
}

function http_percent_encode(text: string, keep_slash: boolean) -> string {
    let raw = bytes.from_string(text)
    let mutable out = new_string_builder()
    let mutable index = 0
    let count = bytes.length(raw)
    while index < count {
        let code = bytes.at(raw, index)
        let unreserved = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 45 or code == 95 or code == 46 or code == 126
        let keep = unreserved or (keep_slash and code == 47)
        if keep then {
            out.append_char(code as character)
        } else {
            out.append_char('%')
            let high = (code >> 4) & 15
            let low = code & 15
            let mutable high_ch = 48 + high
            if high >= 10 then { high_ch = 65 + high - 10 }
            let mutable low_ch = 48 + low
            if low >= 10 then { low_ch = 65 + low - 10 }
            out.append_char(high_ch as character)
            out.append_char(low_ch as character)
        }
        index += 1
    }
    return out.to_string()
}

function http_percent_decode(text: string) -> Result<string, Error> {
    let mutable out = new_string_builder()
    let mutable index = 0
    let count = strings.length(text)
    while index < count {
        let ch = text[index]
        let code = ch as integer
        if code == 37 then {
            let raw = bytes.new()
            while index < count and (text[index] as integer) == 37 {
                if index + 2 >= count then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_input,
                        message: "http.percent_decode: truncated percent escape"))
                }
                let hi_char = text[index + 1]
                let lo_char = text[index + 2]
                let hi = http_hex_value(hi_char as integer)
                let lo = http_hex_value(lo_char as integer)
                if hi < 0 or lo < 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_input,
                        message: "http.percent_decode: invalid percent escape"))
                }
                bytes.append(raw, hi * 16 + lo)
                index += 3
            }
            out.append(utf8.to_valid_string(raw))
        } else if code == 43 then {
            out.append_char(32 as character)
            index += 1
        } else {
            out.append_char(ch)
            index += 1
        }
    }
    return Result.ok(value: out.to_string())
}

function http_path_escape(text: string) -> string {
    return http_percent_encode(text, false)
}

function http_query_escape(text: string) -> string {
    return http_percent_encode(text, false)
}

function http_query_unescape(text: string) -> Result<string, Error> {
    return http_percent_decode(text)
}

function http_join_path(base: string, elements: [string]) -> string {
    let mutable out = new_string_builder()
    out.append(base)
    let mutable index = 0
    while index < elements.length() {
        let piece = elements[index]
        let piece_length = strings.length(piece)
        if piece_length > 0 then {
            let current = out.to_string()
            let needs_separator = current.length() > 0 and (current[current.length() - 1] as integer) != 47 and (piece[0] as integer) != 47
            if needs_separator then {
                out.append_char('/')
            }
            out.append(piece)
        }
        index += 1
    }
    return out.to_string()
}

// Query string values.  Keys and values are stored decoded in declaration
// order; duplicate keys are preserved.  Operations return new values, matching
// the immutable header API above.

record QueryValues {
    pairs: [HttpHeader],
}

function http_query_parse(text: string) -> Result<QueryValues, Error> {
    let mutable pairs: [HttpHeader] = []
    let mutable start = 0
    let count = text.length()
    while start <= count {
        let mutable finish = start
        while finish < count and text[finish] != '&' {
            finish += 1
        }
        let mutable piece = text[from start until finish]
        if piece.length() > 0 then {
            let mutable equals_index = -1
            let mutable i = 0
            while i < piece.length() {
                if piece[i] == '=' then {
                    equals_index = i
                    break
                }
                i += 1
            }
            let mutable raw_key = piece
            let mutable raw_value = ""
            if equals_index >= 0 then {
                raw_key = piece[from 0 until equals_index]
                raw_value = piece[from equals_index + 1 until piece.length()]
            }
            let decoded_key = http_percent_decode(raw_key)
            when decoded_key is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: key_text) => {
                    let decoded_value = http_percent_decode(raw_value)
                    when decoded_value is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: value_text) => {
                            pairs.push(HttpHeader(name: key_text, value: value_text))
                        }
                    }
                }
            }
        }
        start = finish + 1
    }
    return Result.ok(value: QueryValues(pairs: pairs))
}

function http_query_get_all(values: QueryValues, key: string) -> [string] {
    let mutable out: [string] = []
    let mutable index = 0
    while index < values.pairs.length() {
        if values.pairs[index].name == key then {
            out.push(values.pairs[index].value)
        }
        index += 1
    }
    return out
}

function http_query_get(values: QueryValues, key: string) -> Option<string> {
    let matches = http_query_get_all(values, key)
    if matches.length() == 0 then {
        return Option.none
    }
    return Option.some(value: matches[0])
}

function http_query_has(values: QueryValues, key: string) -> boolean {
    return http_query_get_all(values, key).length() > 0
}

function http_query_add(values: QueryValues, key: string, value: string) -> QueryValues {
    let mutable pairs: [HttpHeader] = []
    let mutable index = 0
    while index < values.pairs.length() {
        pairs.push(values.pairs[index])
        index += 1
    }
    pairs.push(HttpHeader(name: key, value: value))
    return QueryValues(pairs: pairs)
}

function http_query_set(values: QueryValues, key: string, value: string) -> QueryValues {
    let mutable pairs: [HttpHeader] = []
    let mutable index = 0
    while index < values.pairs.length() {
        if values.pairs[index].name != key then {
            pairs.push(values.pairs[index])
        }
        index += 1
    }
    pairs.push(HttpHeader(name: key, value: value))
    return QueryValues(pairs: pairs)
}

function http_query_remove(values: QueryValues, key: string) -> QueryValues {
    let mutable pairs: [HttpHeader] = []
    let mutable index = 0
    while index < values.pairs.length() {
        if values.pairs[index].name != key then {
            pairs.push(values.pairs[index])
        }
        index += 1
    }
    return QueryValues(pairs: pairs)
}

function http_query_encode(values: QueryValues) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < values.pairs.length() {
        if index > 0 then {
            out.append("&")
        }
        out.append(http_query_escape(values.pairs[index].name))
        out.append("=")
        out.append(http_query_escape(values.pairs[index].value))
        index += 1
    }
    return out.to_string()
}

// Reports whether the URL carries a non-empty scheme.
function http_url_is_absolute(url: Url) -> boolean {
    return url.scheme.length() > 0
}

// Returns a fresh copy of the URL record.
function http_url_clone(url: Url) -> Url {
    return Url(
        scheme: url.scheme,
        host: url.host,
        port: url.port,
        path: url.path,
        query: url.query,
        fragment: url.fragment)
}

// Returns a fresh copy of the query values parameter list.
function http_query_clone(values: QueryValues) -> QueryValues {
    let mutable pairs: [HttpHeader] = []
    let mutable index = 0
    while index < values.pairs.length() {
        pairs.push(HttpHeader(name: values.pairs[index].name, value: values.pairs[index].value))
        index += 1
    }
    return QueryValues(pairs: pairs)
}

function http_canonical_header_key(key: string) -> string {
    let count = key.length()
    if count == 0 then {
        return key
    }
    let mutable index = 0
    while index < count {
        if not http_is_token_char(key[index]) then {
            return key
        }
        index += 1
    }
    let mutable out = new_string_builder()
    let mutable upper = true
    index = 0
    while index < count {
        let code = key[index] as integer
        if upper then {
            if code >= 97 and code <= 122 then {
                out.append_char((code - 32) as character)
            } else {
                out.append_char(key[index])
            }
            upper = false
        } else {
            if code == 45 then {
                out.append_char(key[index])
                upper = true
            } else {
                if code >= 65 and code <= 90 then {
                    out.append_char((code + 32) as character)
                } else {
                    out.append_char(key[index])
                }
            }
        }
        index += 1
    }
    return out.to_string()
}
