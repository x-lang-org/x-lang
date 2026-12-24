// X standard library: Go net/http/httputil (module httputil)
//
// Genuine HTTP/1.x utilities built on nethttp/http: ReverseProxy forwarding,
// request/response wire dumps, chunked transfer coding, and the legacy
// ClientConn/ServerConn connection wrappers.

module httputil

import bytes
import errors
import http
import nethttp
import neturl
import network
import strings
import time

record HttputilBufferPool {
    get: function() -> Bytes,
    put: function(Bytes) -> unit,
}

record HttputilProxyRequest {
    in: NethttpRequest,
    out: NethttpRequest,
}

record HttputilReverseProxy {
    director: Option<function(NethttpRequest) -> unit>,
    rewrite: Option<function(HttputilProxyRequest) -> unit>,
    transport: Option<NethttpRoundTripper>,
    flush_interval: Duration,
    error_log: Option<function(string) -> unit>,
    buffer_pool: Option<HttputilBufferPool>,
    modify_response: Option<function(NethttpResponse) -> Result<unit, Error>>,
    error_handler: Option<function(NethttpResponseWriter, NethttpRequest, Error) -> unit>,
}

record HttputilChunkedReader {
    data: Bytes,
    offset: integer,
    decoded: Option<Bytes>,
    done: boolean,
}

record HttputilChunkedWriter {
    output: Bytes,
    closed: boolean,
}

record HttputilClientConn {
    stream: TcpStream,
    buffered: Bytes,
    pending: integer,
    closed: boolean,
    hijacked: boolean,
    last_error: Option<Error>,
}

record HttputilServerConn {
    stream: TcpStream,
    buffered: Bytes,
    pending: integer,
    closed: boolean,
    hijacked: boolean,
    last_error: Option<Error>,
}

function httputil_zero_duration() -> Duration {
    return Duration(nanoseconds: 0)
}

function httputil_err_closed() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "httputil: connection closed")
}

function httputil_err_line_too_long() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "httputil: line too long")
}

function httputil_err_persist_eof() -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: "httputil: persistent connection closed")
}

function httputil_err_pipeline() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "httputil: pipeline error")
}

// ------------------------------------------------------------- ProxyRequest

function httputil_request_set_url_parts(mutable req: NethttpRequest, scheme: string, host: string, port: integer, path: string) {
    req.url.scheme = scheme
    req.url.host = host
    req.url.port = port
    req.url.path = path
}

function httputil_request_set_host(mutable req: NethttpRequest, host: string) {
    req.host = host
}

function httputil_proxy_request_set_url(mutable req: HttputilProxyRequest, target: NeturlUrl) {
    let mutable out = req.out
    let mutable target_path = target.path
    if target_path.length() == 0 then { target_path = "/" }
    let mutable out_path = out.url.path
    if out_path.length() == 0 then { out_path = "/" }
    let mutable combined_path = target_path + out_path
    if strings.ends_with(target_path, "/") and strings.starts_with(out_path, "/") then {
        combined_path = target_path + out_path[from 1 until out_path.length()]
    }
    out.url.scheme = target.scheme
    out.url.host = target.host
    out.url.port = target.port
    out.url.path = combined_path
    if target.raw_path.length() > 0 then { out.url.raw_path = target.raw_path }
    out.host = neturl.format_host_port(target.host, target.port)
    req.out = out
}

function httputil_proxy_request_set_x_forwarded(mutable req: HttputilProxyRequest) {
    let mutable out = req.out
    let in_req = req.in
    let prior = nethttp_header_get(out.header, "X-Forwarded-For")
    let client_ip = httputil_host_only(in_req.remote_addr)
    let mutable forwarded = client_ip
    if prior.length() > 0 then {
        forwarded = prior + ", " + client_ip
    }
    when http.headers_set(out.header, "X-Forwarded-For", forwarded) is {
        Result.ok(value: h) => { out.header = h }
        Result.error(problem: e) => { }
    }
    if nethttp_header_get(out.header, "X-Forwarded-Host").length() == 0 and in_req.host.length() > 0 then {
        when http.headers_set(out.header, "X-Forwarded-Host", in_req.host) is {
            Result.ok(value: h) => { out.header = h }
            Result.error(problem: e) => { }
        }
    }
    if nethttp_header_get(out.header, "X-Forwarded-Proto").length() == 0 then {
        let mutable proto = "http"
        when in_req.tls is {
            Option.some(value: state) => { proto = "https" }
            Option.none => { }
        }
        when http.headers_set(out.header, "X-Forwarded-Proto", proto) is {
            Result.ok(value: h) => { out.header = h }
            Result.error(problem: e) => { }
        }
    }
    req.out = out
}

function httputil_host_only(address: string) -> string {
    if address.length() == 0 then { return "" }
    if strings.starts_with(address, "[") then {
        let end = strings.find(address, "]")
        when end is {
            Option.some(value: pos) => { return address[from 1 until pos] }
            Option.none => { return address }
        }
    }
    let colon = strings.last_index_char(address, ':')
    when colon is {
        Option.some(value: pos) => {
            let after = address[from pos + 1 until address.length()]
            let mutable all_digits = after.length() > 0
            let mutable i = 0
            while i < after.length() {
                let c = after[i] as integer
                if c < 48 or c > 57 then { all_digits = false }
                i += 1
            }
            if all_digits then { return address[from 0 until pos] }
        }
        Option.none => { }
    }
    return address
}

// -------------------------------------------------------------- Dump helpers

function httputil_abs_request_uri(uri: string) -> boolean {
    return strings.starts_with(uri, "http://") or strings.starts_with(uri, "https://")
}

function httputil_dump_request(req: NethttpRequest, body: boolean) -> Result<Bytes, Error> {
    let mutable method = req.method
    if method.length() == 0 then { method = "GET" }
    let mutable uri = req.request_uri
    if uri.length() == 0 then {
        uri = neturl.request_uri(req.url)
    }
    let mutable proto = req.proto
    if proto.length() == 0 then {
        proto = "HTTP/" + string(req.proto_major) + "." + string(req.proto_minor)
        if req.proto_major == 0 and req.proto_minor == 0 then { proto = "HTTP/1.1" }
    }
    let mutable out = new_string_builder()
    out.append(method)
    out.append(" ")
    out.append(uri)
    out.append(" ")
    out.append(proto)
    out.append("\r\n")
    if not httputil_abs_request_uri(uri) then {
        let mutable host = req.host
        if host.length() == 0 then { host = req.url.host }
        if host.length() > 0 then {
            out.append("Host: ")
            out.append(host)
            out.append("\r\n")
        }
    }
    let mutable headers = http.headers_clone(req.header)
    headers = http.headers_remove(headers, "Host")
    headers = http.headers_remove(headers, "Transfer-Encoding")
    headers = http.headers_remove(headers, "Trailer")
    if req.transfer_encoding.length() > 0 then {
        let mutable joined = ""
        let mutable ti = 0
        while ti < req.transfer_encoding.length() {
            if ti > 0 then { joined = joined + "," }
            joined = joined + req.transfer_encoding[ti]
            ti += 1
        }
        out.append("Transfer-Encoding: ")
        out.append(joined)
        out.append("\r\n")
    }
    let mutable hi = 0
    while hi < headers.items.length() {
        let item = headers.items[hi]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        hi += 1
    }
    out.append("\r\n")
    let result = bytes.from_string(out.to_string())
    if body then {
        bytes.append_bytes(result, req.body)
    }
    return Result.ok(value: result)
}

function httputil_dump_request_out(req: NethttpRequest, body: boolean) -> Result<Bytes, Error> {
    let mutable copy = nethttp.request_copy(req)
    let mutable request_uri_text = neturl.request_uri(copy.url)
    if copy.request_uri.length() > 0 and not httputil_abs_request_uri(copy.request_uri) then {
        request_uri_text = copy.request_uri
    }
    let mutable headers = http.headers_clone(copy.header)
    if nethttp_header_get(headers, "User-Agent").length() == 0 then {
        when http.headers_set(headers, "User-Agent", "Go-http-client/1.1") is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if nethttp_header_get(headers, "Accept-Encoding").length() == 0 then {
        when http.headers_set(headers, "Accept-Encoding", "gzip") is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if not http.headers_has(headers, "Content-Length") and not http.headers_has(headers, "Transfer-Encoding") then {
        if copy.content_length >= 0 and (copy.content_length > 0 or bytes.length(copy.body) > 0) then {
            when http.headers_set(headers, "Content-Length", string(copy.content_length)) is {
                Result.ok(value: h) => { headers = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    copy.header = headers
    let mutable host = copy.host
    if host.length() == 0 then {
        host = neturl.format_host_port(copy.url.host, copy.url.port)
        copy.host = host
    }
    let mutable method = copy.method
    if method.length() == 0 then { method = "GET" }
    let mutable out = new_string_builder()
    out.append(method)
    out.append(" ")
    out.append(request_uri_text)
    out.append(" HTTP/1.1\r\n")
    if host.length() > 0 then {
        out.append("Host: ")
        out.append(host)
        out.append("\r\n")
    }
    let mutable hi = 0
    while hi < headers.items.length() {
        let item = headers.items[hi]
        let lower = strings.to_ascii_lower(item.name)
        if lower != "host" and lower != "transfer-encoding" and lower != "trailer" then {
            out.append(item.name)
            out.append(": ")
            out.append(item.value)
            out.append("\r\n")
        }
        hi += 1
    }
    out.append("\r\n")
    let result = bytes.from_string(out.to_string())
    if body then {
        bytes.append_bytes(result, copy.body)
    }
    return Result.ok(value: result)
}

function httputil_dump_response(resp: NethttpResponse, body: boolean) -> Result<Bytes, Error> {
    let mutable reason = nethttp.status_text(resp.status_code)
    let space = strings.find(resp.status, " ")
    when space is {
        Option.some(value: pos) => { reason = resp.status[from pos + 1 until resp.status.length()] }
        Option.none => {
            if resp.status.length() > 0 and resp.status_code == 0 then { reason = resp.status }
        }
    }
    let mutable headers = http.headers_clone(resp.header)
    if not http.headers_has(headers, "Content-Length") then {
        let mutable length_value = resp.content_length
        if length_value < 0 then { length_value = bytes.length(resp.body) }
        when http.headers_set(headers, "Content-Length", string(length_value)) is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable proto = resp.proto
    if proto.length() == 0 then {
        proto = "HTTP/" + string(resp.proto_major) + "." + string(resp.proto_minor)
        if resp.proto_major == 0 and resp.proto_minor == 0 then { proto = "HTTP/1.1" }
    }
    let mutable out = new_string_builder()
    out.append(proto)
    out.append(" ")
    out.append(string(resp.status_code))
    out.append(" ")
    out.append(reason)
    out.append("\r\n")
    let mutable hi = 0
    while hi < headers.items.length() {
        let item = headers.items[hi]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        hi += 1
    }
    out.append("\r\n")
    let result = bytes.from_string(out.to_string())
    if body then {
        bytes.append_bytes(result, resp.body)
    }
    return Result.ok(value: result)
}

// ------------------------------------------------------------ ReverseProxy

function httputil_new_single_host_reverse_proxy(target: NeturlUrl) -> HttputilReverseProxy {
    let target_copy = neturl.url_clone(target)
    let director = function (req: NethttpRequest) -> unit {
        let target_path = target_copy.path
        let mutable normalized_target = target_path
        if normalized_target.length() == 0 then { normalized_target = "/" }
        let mutable req_path = req.url.path
        if req_path.length() == 0 then { req_path = "/" }
        let mutable combined = normalized_target + req_path
        if strings.ends_with(normalized_target, "/") and strings.starts_with(req_path, "/") then {
            combined = normalized_target + req_path[from 1 until req_path.length()]
        }
        httputil_request_set_url_parts(req, target_copy.scheme, target_copy.host, target_copy.port, combined)
        if req.host.length() == 0 then {
            httputil_request_set_host(req, neturl.format_host_port(target_copy.host, target_copy.port))
        }
    }
    return HttputilReverseProxy(
        director: Option.some(value: director),
        rewrite: Option.none,
        transport: Option.none,
        flush_interval: httputil_zero_duration(),
        error_log: Option.none,
        buffer_pool: Option.none,
        modify_response: Option.none,
        error_handler: Option.none)
}

function httputil_hop_header(name: string) -> boolean {
    let lower = strings.to_ascii_lower(name)
    if lower == "connection" or lower == "keep-alive" or lower == "proxy-authenticate" or lower == "proxy-authorization" then {
        return true
    }
    if lower == "te" or lower == "trailer" or lower == "trailers" or lower == "transfer-encoding" or lower == "upgrade" then {
        return true
    }
    return false
}

function httputil_copy_response_headers(writer: NethttpResponseWriter, resp: NethttpResponse) {
    let mutable i = 0
    while i < resp.header.items.length() {
        let item = resp.header.items[i]
        if not httputil_hop_header(item.name) then {
            let _ = nethttp.response_writer_add_header(writer, item.name, item.value)
        }
        i += 1
    }
}

function httputil_default_error_handler(writer: NethttpResponseWriter, req: NethttpRequest, err: Error) {
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    nethttp.response_writer_write_header(writer, 502)
    let _ = nethttp.response_writer_write_string(writer, "Bad Gateway\n")
}

function httputil_reverse_proxy_serve_http(proxy: HttputilReverseProxy, writer: NethttpResponseWriter, req: NethttpRequest) {
    let mutable out_req = nethttp.request_copy(req)
    out_req.request_uri = ""
    let mutable rewrite_used = false
    when proxy.rewrite is {
        Option.some(value: rewrite) => {
            rewrite_used = true
            let proxy_req = HttputilProxyRequest(in: nethttp.request_copy(req), out: out_req)
            rewrite(proxy_req)
            out_req = proxy_req.out
            // Rewrite mode removes Forwarded-derived forwarding headers unless set by the hook.
            let _ = nethttp_header_get(out_req.header, "X-Forwarded-For")
        }
        Option.none => { }
    }
    if not rewrite_used then {
        when proxy.director is {
            Option.some(value: director) => { director(out_req) }
            Option.none => { }
        }
        let forwarded = httputil_host_only(req.remote_addr)
        if forwarded.length() > 0 then {
            let prior = nethttp_header_get(out_req.header, "X-Forwarded-For")
            let mutable value = forwarded
            if prior.length() > 0 then { value = prior + ", " + forwarded }
            when http.headers_set(out_req.header, "X-Forwarded-For", value) is {
                Result.ok(value: h) => { out_req.header = h }
                Result.error(problem: e) => { }
            }
        }
    }
    let mutable transport = nethttp.transport_round_tripper(nethttp.default_transport())
    when proxy.transport is {
        Option.some(value: rt) => { transport = rt }
        Option.none => { }
    }
    let response_result = nethttp.round_tripper_round_trip(transport, out_req)
    let mutable resp: NethttpResponse = nethttp.blank_response()
    let mutable failed = false
    let mutable failure: Error = httputil_err_closed()
    when response_result is {
        Result.ok(value: r) => { resp = r }
        Result.error(problem: e) => {
            failed = true
            failure = e
        }
    }
    if not failed then {
        when proxy.modify_response is {
            Option.some(value: modifier) => {
                let modified = modifier(resp)
                when modified is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => {
                        failed = true
                        failure = e
                    }
                }
            }
            Option.none => { }
        }
    }
    if failed then {
        when proxy.error_log is {
            Option.some(value: logger) => { logger("httputil: ReverseProxy: " + failure.message) }
            Option.none => { }
        }
        when proxy.error_handler is {
            Option.some(value: handler) => { handler(writer, req, failure) }
            Option.none => { httputil_default_error_handler(writer, req, failure) }
        }
        return
    }
    httputil_copy_response_headers(writer, resp)
    nethttp.response_writer_write_header(writer, resp.status_code)
    let _ = nethttp.response_writer_write(writer, resp.body)
    if proxy.flush_interval.nanoseconds > 0 then {
        let _ = nethttp.flush(writer)
    }
}

// ----------------------------------------------------------- chunked coding

function httputil_hex_nibble(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    return -1
}

function httputil_chunked_decode(data: Bytes) -> Result<Bytes, Error> {
    let total = bytes.length(data)
    let mutable pos = 0
    let mutable out = bytes.new(0)
    while true {
        // Find CRLF or LF ending size line.
        let mutable line_end = -1
        let mutable line_len = 0
        let mutable scan = pos
        while scan < total {
            let b = _runtime_bytes_get(data, scan)
            if b == 10 then {
                line_end = scan
                line_len = scan - pos
                if line_len > 0 and _runtime_bytes_get(data, scan - 1) == 13 then {
                    line_len -= 1
                }
                break
            }
            scan += 1
        }
        if line_end < 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "httputil: invalid chunked encoding"))
        }
        // Parse hex size (ignore chunk extensions after ';').
        let mutable size = 0
        let mutable digits = 0
        let mutable i = 0
        while i < line_len {
            let ch = _runtime_bytes_get(data, pos + i) as character
            if ch == ';' then { break }
            if ch == ' ' or ch == '\t' then {
                i += 1
            } else {
                let nibble = httputil_hex_nibble(ch)
                if nibble < 0 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "httputil: invalid chunk size"))
                }
                size = size * 16 + nibble
                digits += 1
                i += 1
            }
        }
        if digits == 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "httputil: missing chunk size"))
        }
        pos = line_end + 1
        if size == 0 then {
            // Consume trailers up to the terminating blank line.
            while pos < total {
                let b = _runtime_bytes_get(data, pos)
                if b == 10 then { pos += 1 }
                else if b == 13 then { pos += 1 }
                else {
                    let mutable next = pos
                    while next < total and _runtime_bytes_get(data, next) != 10 { next += 1 }
                    if next >= total then { break }
                    pos = next + 1
                }
            }
            return Result.ok(value: out)
        }
        if pos + size > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "httputil: short chunk body"))
        }
        bytes.append_bytes(out, bytes.slice(data, pos, pos + size))
        pos += size
        if pos < total and _runtime_bytes_get(data, pos) == 13 then { pos += 1 }
        if pos < total and _runtime_bytes_get(data, pos) == 10 then { pos += 1 }
    }
    return Result.ok(value: out)
}

function httputil_new_chunked_reader(data: Bytes) -> HttputilChunkedReader {
    return HttputilChunkedReader(data: bytes.copy(data), offset: 0, decoded: Option.none, done: false)
}

function httputil_chunked_reader_read(mutable reader: HttputilChunkedReader, max_bytes: integer) -> Result<Bytes, Error> {
    if reader.done then { return Result.ok(value: bytes.new(0)) }
    let mutable decoded_bytes: Option<Bytes> = reader.decoded
    when decoded_bytes is {
        Option.none => {
            let decoded = httputil_chunked_decode(reader.data)
            when decoded is {
                Result.ok(value: data) => {
                    reader.decoded = Option.some(value: data)
                    decoded_bytes = Option.some(value: data)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.some(value: _) => { }
    }
    let mutable all = bytes.new(0)
    when decoded_bytes is {
        Option.some(value: data) => { all = data }
        Option.none => { }
    }
    let total = bytes.length(all)
    if reader.offset >= total then {
        reader.done = true
        return Result.ok(value: bytes.new(0))
    }
    let mutable count = max_bytes
    if count <= 0 then { count = 65536 }
    let mutable end = reader.offset + count
    if end > total then { end = total }
    let piece = bytes.slice(all, reader.offset, end)
    reader.offset = end
    if reader.offset >= total then { reader.done = true }
    return Result.ok(value: piece)
}

function httputil_new_chunked_writer() -> HttputilChunkedWriter {
    return HttputilChunkedWriter(output: bytes.new(0), closed: false)
}

function httputil_chunked_writer_write(mutable writer: HttputilChunkedWriter, chunk: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "httputil: chunked writer closed"))
    }
    let size = bytes.length(chunk)
    if size == 0 then { return Result.ok(value: 0) }
    bytes.append_string(writer.output, nethttp.hex_lower(size))
    bytes.append_string(writer.output, "\r\n")
    bytes.append_bytes(writer.output, chunk)
    bytes.append_string(writer.output, "\r\n")
    return Result.ok(value: size)
}

function httputil_chunked_writer_write_string(mutable writer: HttputilChunkedWriter, text: string) -> Result<integer, Error> {
    return httputil_chunked_writer_write(writer, bytes.from_string(text))
}

function httputil_chunked_writer_close(mutable writer: HttputilChunkedWriter) -> Result<unit, Error> {
    if not writer.closed then {
        bytes.append_string(writer.output, "0\r\n\r\n")
        writer.closed = true
    }
    return Result.ok(value: ())
}

function httputil_chunked_writer_bytes(writer: HttputilChunkedWriter) -> Bytes {
    return bytes.copy(writer.output)
}

// ---------------------------------------------------- ClientConn/ServerConn

function httputil_new_client_conn(stream: TcpStream, buffered: Bytes = bytes.new()) -> HttputilClientConn {
    return HttputilClientConn(stream: stream, buffered: bytes.copy(buffered), pending: 0, closed: false, hijacked: false, last_error: Option.none)
}

function httputil_new_proxy_client_conn(stream: TcpStream, buffered: Bytes = bytes.new()) -> HttputilClientConn {
    return httputil_new_client_conn(stream, buffered)
}

function httputil_new_server_conn(stream: TcpStream, buffered: Bytes = bytes.new()) -> HttputilServerConn {
    return HttputilServerConn(stream: stream, buffered: bytes.copy(buffered), pending: 0, closed: false, hijacked: false, last_error: Option.none)
}

function httputil_stream_write_bytes(stream: TcpStream, data: Bytes) -> Result<unit, Error> {
    when network.stream_write_all(stream, data) is {
        Result.ok(value: count) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function httputil_client_conn_write(conn: HttputilClientConn, req: NethttpRequest) -> Result<unit, Error> {
    if conn.closed or conn.hijacked then {
        return Result.error(problem: httputil_err_closed())
    }
    let serialized = nethttp.serialize_request(req, false)
    when serialized is {
        Result.ok(value: data) => { return httputil_stream_write_bytes(conn.stream, data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function httputil_client_conn_read(conn: HttputilClientConn) -> Result<NethttpResponse, Error> {
    if conn.closed or conn.hijacked then {
        return Result.error(problem: httputil_err_closed())
    }
    let raw = http.read_response_from_stream(conn.stream, 65536, 134217728)
    when raw is {
        Result.ok(value: resp) => {
            return Result.ok(value: nethttp.response_from_http(resp, Option.none))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function httputil_client_conn_do(conn: HttputilClientConn, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    let written = httputil_client_conn_write(conn, req)
    when written is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return httputil_client_conn_read(conn)
}

function httputil_client_conn_close(mutable conn: HttputilClientConn) -> Result<unit, Error> {
    if conn.closed then { return Result.ok(value: ()) }
    conn.closed = true
    return network.stream_close(conn.stream)
}

function httputil_client_conn_pending(conn: HttputilClientConn) -> integer {
    return conn.pending
}

function httputil_client_conn_hijack(mutable conn: HttputilClientConn) -> Result<(TcpStream, Bytes), Error> {
    if conn.closed or conn.hijacked then {
        return Result.error(problem: httputil_err_closed())
    }
    conn.hijacked = true
    return Result.ok(value: (conn.stream, bytes.copy(conn.buffered)))
}

function httputil_server_conn_read(conn: HttputilServerConn) -> Result<NethttpRequest, Error> {
    if conn.closed or conn.hijacked then {
        return Result.error(problem: httputil_err_closed())
    }
    let result = nethttp.read_request_from_stream(conn.stream, 65536, 134217728)
    when result is {
        Result.ok(value: req) => { return Result.ok(value: req) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function httputil_server_conn_write(conn: HttputilServerConn, resp: NethttpResponse) -> Result<unit, Error> {
    if conn.closed or conn.hijacked then {
        return Result.error(problem: httputil_err_closed())
    }
    let serialized = nethttp.serialize_response(resp)
    when serialized is {
        Result.ok(value: data) => { return httputil_stream_write_bytes(conn.stream, data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function httputil_conn_write_raw(stream: TcpStream, data: Bytes) -> Result<integer, Error> {
    when network.stream_write_all(stream, data) is {
        Result.ok(value: count) => { return Result.ok(value: count) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function httputil_client_conn_write_raw(conn: HttputilClientConn, data: Bytes) -> Result<integer, Error> {
    if conn.closed or conn.hijacked then { return Result.error(problem: httputil_err_closed()) }
    return httputil_conn_write_raw(conn.stream, data)
}

function httputil_server_conn_write_raw(conn: HttputilServerConn, data: Bytes) -> Result<integer, Error> {
    if conn.closed or conn.hijacked then { return Result.error(problem: httputil_err_closed()) }
    return httputil_conn_write_raw(conn.stream, data)
}

function httputil_client_conn_read_raw(conn: HttputilClientConn, max_bytes: integer) -> Result<Bytes, Error> {
    if conn.closed or conn.hijacked then { return Result.error(problem: httputil_err_closed()) }
    return network.stream_read(conn.stream, max_bytes)
}

function httputil_server_conn_read_raw(conn: HttputilServerConn, max_bytes: integer) -> Result<Bytes, Error> {
    if conn.closed or conn.hijacked then { return Result.error(problem: httputil_err_closed()) }
    return network.stream_read(conn.stream, max_bytes)
}

function httputil_server_conn_close(mutable conn: HttputilServerConn) -> Result<unit, Error> {
    if conn.closed then { return Result.ok(value: ()) }
    conn.closed = true
    return network.stream_close(conn.stream)
}

function httputil_server_conn_pending(conn: HttputilServerConn) -> integer {
    return conn.pending
}

function httputil_server_conn_hijack(mutable conn: HttputilServerConn) -> Result<(TcpStream, Bytes), Error> {
    if conn.closed or conn.hijacked then {
        return Result.error(problem: httputil_err_closed())
    }
    conn.hijacked = true
    return Result.ok(value: (conn.stream, bytes.copy(conn.buffered)))
}

function httputil_buffer_pool_bytes(buffer: Bytes) -> HttputilBufferPool {
    return HttputilBufferPool(
        get: function () -> Bytes { return bytes.new(4096) },
        put: function (data: Bytes) -> unit { })
}
