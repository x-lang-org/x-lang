import bytes
import errors
import http
import nethttp
import nethttptest
import network
import parse
import strings
import testing
import threadx
import time

record KaResponse {
    status: integer,
    head: string,
    body: Bytes,
}

function ka_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function ka_body_text(body: Bytes) -> string {
    let mutable text = ""
    when bytes.to_string(body) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { testing.fail("body decode: " + e.message) }
    }
    return text
}

function ka_server_port(url: string) -> integer {
    let parts = strings.split(url, ":")
    let mutable port = 0
    if parts.length() >= 3 then {
        when parse.integer(parts[2]) is {
            Result.ok(value: n) => { port = n }
            Result.error(problem: e) => { testing.fail("url port parse: " + e.message) }
        }
    }
    return port
}

function ka_connect(port: integer) -> TcpStream {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_connect(SocketAddress(ip: ip, port: port)) is {
        Result.ok(value: stream) => { return stream }
        Result.error(problem: e) => { testing.fail("connect: " + e.message) }
    }
    return TcpStream(handle: 0)
}

function ka_send(stream: TcpStream, text: string) {
    when network.stream_write_all(stream, bytes.from_string(text)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("write: " + e.message) }
    }
}

function ka_fill(stream: TcpStream, pending: Bytes) -> boolean {
    when network.stream_read(stream, 4096) is {
        Result.ok(value: chunk) => {
            if bytes.length(chunk) == 0 then { return false }
            bytes.append_bytes(pending, chunk)
            return true
        }
        Result.error(problem: e) => { return false }
    }
    return false
}

function ka_read_head(stream: TcpStream, pending: Bytes) -> Result<string, Error> {
    let delimiter = bytes.from_string("\r\n\r\n")
    while true {
        when bytes.find(pending, delimiter) is {
            Option.some(value: index) => {
                let head_bytes = bytes.slice(pending, 0, index + 4)
                let rest = bytes.slice(pending, index + 4, bytes.length(pending))
                bytes.clear(pending)
                bytes.append_bytes(pending, rest)
                return bytes.to_string(head_bytes)
            }
            Option.none => { }
        }
        if not ka_fill(stream, pending) then {
            return Result.error(problem: ka_error("eof reading response head"))
        }
    }
    return Result.error(problem: ka_error("unreachable"))
}

function ka_read_n(stream: TcpStream, pending: Bytes, count: integer) -> Result<Bytes, Error> {
    if count == 0 then { return Result.ok(value: bytes.new()) }
    while bytes.length(pending) < count {
        if not ka_fill(stream, pending) then {
            return Result.error(problem: ka_error("eof reading response body"))
        }
    }
    let piece = bytes.slice(pending, 0, count)
    let rest = bytes.slice(pending, count, bytes.length(pending))
    bytes.clear(pending)
    bytes.append_bytes(pending, rest)
    return Result.ok(value: piece)
}

function ka_read_line(stream: TcpStream, pending: Bytes) -> Result<string, Error> {
    while true {
        let total = bytes.length(pending)
        let mutable line_end = -1
        let mutable i = 0
        while i < total {
            if _runtime_bytes_get(pending, i) == 10 then {
                line_end = i
                break
            }
            i += 1
        }
        if line_end >= 0 then {
            let line_bytes = bytes.slice(pending, 0, line_end + 1)
            let rest = bytes.slice(pending, line_end + 1, bytes.length(pending))
            bytes.clear(pending)
            bytes.append_bytes(pending, rest)
            when bytes.to_string(line_bytes) is {
                Result.ok(value: text) => {
                    let mutable trimmed = text
                    while trimmed.length() > 0 and (trimmed[trimmed.length() - 1] == '\r' or trimmed[trimmed.length() - 1] == '\n') {
                        trimmed = trimmed[from 0 until trimmed.length() - 1]
                    }
                    return Result.ok(value: trimmed)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        if not ka_fill(stream, pending) then {
            return Result.error(problem: ka_error("eof reading line"))
        }
    }
    return Result.error(problem: ka_error("unreachable"))
}

function ka_find_header(head: string, name: string) -> string {
    let wanted = strings.to_ascii_lower(name)
    let lines = strings.split(head, "\r\n")
    let mutable i = 1
    while i < lines.length() {
        let line = lines[i]
        let lower = strings.to_ascii_lower(line)
        if strings.starts_with(lower, wanted + ":") then {
            return strings.trim(line[from wanted.length() + 1 until line.length()])
        }
        i += 1
    }
    return ""
}

function ka_parse_status(head: string) -> integer {
    let end = strings.find(head, "\r\n")
    let mutable first = head
    when end is {
        Option.some(value: pos) => { first = head[from 0 until pos] }
        Option.none => { }
    }
    let parts = strings.split(first, " ")
    let mutable code = 0
    if parts.length() >= 2 then {
        when parse.integer(parts[1]) is {
            Result.ok(value: n) => { code = n }
            Result.error(problem: e) => { testing.fail("status parse: " + e.message) }
        }
    }
    return code
}

function ka_http_status_allows_body(code: integer) -> boolean {
    if code >= 100 and code < 200 then { return false }
    if code == 204 or code == 304 then { return false }
    return true
}

function ka_read_chunked(stream: TcpStream, pending: Bytes) -> Result<Bytes, Error> {
    let out = bytes.new()
    while true {
        let line_result = ka_read_line(stream, pending)
        let mutable line = ""
        when line_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: text) => { line = text }
        }
        let mutable size_text = line
        let semi = strings.find(line, ";")
        when semi is {
            Option.some(value: pos) => { size_text = line[from 0 until pos] }
            Option.none => { }
        }
        size_text = strings.trim(size_text)
        let size_result = http.parse_hex_size(size_text)
        let mutable size = 0
        when size_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: n) => { size = n }
        }
        if size == 0 then {
            while true {
                let trailer_result = ka_read_line(stream, pending)
                let mutable trailer = ""
                when trailer_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: text) => { trailer = text }
                }
                if trailer.length() == 0 then { break }
            }
            return Result.ok(value: out)
        }
        let piece_result = ka_read_n(stream, pending, size)
        when piece_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: piece) => { bytes.append_bytes(out, piece) }
        }
        let crlf_result = ka_read_n(stream, pending, 2)
        when crlf_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: crlf) => { }
        }
    }
    return Result.ok(value: out)
}

function ka_read_response(stream: TcpStream, pending: Bytes, head_only: boolean) -> Result<KaResponse, Error> {
    let head_result = ka_read_head(stream, pending)
    let mutable head = ""
    when head_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { head = text }
    }
    let status = ka_parse_status(head)
    if head_only or not ka_http_status_allows_body(status) then {
        return Result.ok(value: KaResponse(status: status, head: head, body: bytes.new()))
    }
    let te = strings.to_ascii_lower(ka_find_header(head, "Transfer-Encoding"))
    if strings.contains(te, "chunked") then {
        let body_result = ka_read_chunked(stream, pending)
        when body_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: body) => {
                return Result.ok(value: KaResponse(status: status, head: head, body: body))
            }
        }
    }
    let cl_text = ka_find_header(head, "Content-Length")
    if cl_text.length() > 0 then {
        let mutable count = 0
        when parse.integer(cl_text) is {
            Result.ok(value: n) => { count = n }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let body_result = ka_read_n(stream, pending, count)
        when body_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: body) => {
                return Result.ok(value: KaResponse(status: status, head: head, body: body))
            }
        }
    }
    // Close-delimited body.
    let body = bytes.new()
    while true {
        if bytes.length(pending) > 0 then {
            bytes.append_bytes(body, pending)
            bytes.clear(pending)
        }
        if not ka_fill(stream, pending) then { break }
    }
    if bytes.length(pending) > 0 then {
        bytes.append_bytes(body, pending)
        bytes.clear(pending)
    }
    return Result.ok(value: KaResponse(status: status, head: head, body: body))
}

function ka_is_closed(stream: TcpStream, pending: Bytes) -> boolean {
    if bytes.length(pending) > 0 then { return false }
    when network.stream_read(stream, 1) is {
        Result.ok(value: data) => { return bytes.length(data) == 0 }
        Result.error(problem: e) => { return true }
    }
    return true
}

function ka_handler(mutable counts: [integer]) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        counts[0] += 1
        let path = req.url.path
        if path == "/hello" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "hello")
            return
        }
        if path == "/echo" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, req.body)
            return
        }
        if path == "/close" then {
            let _ = nethttp.response_writer_set_header(writer, "Connection", "close")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "closing")
            return
        }
        if path == "/chunked" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "part1")
            let _ = nethttp.flush(writer)
            let _ = nethttp.response_writer_write_string(writer, "part2")
            let _ = nethttp.flush(writer)
            return
        }
        if path == "/head" then {
            let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "hello")
            return
        }
        if path == "/nocontent" then {
            nethttp.response_writer_write_header(writer, 204)
            let _ = nethttp.response_writer_write_string(writer, "must-not-appear")
            return
        }
        if path == "/notmodified" then {
            nethttp.response_writer_write_header(writer, 304)
            let _ = nethttp.response_writer_write_string(writer, "must-not-appear")
            return
        }
        nethttp.not_found(writer, req)
    })
}

function test_client_reuses_keepalive_connection() {
    let mutable counts = [0]
    let mutable server = nethttptest.new_server(ka_handler(counts))
    let client = nethttptest.server_client(server)
    when nethttp.client_get(client, server.url + "/hello") is {
        Result.ok(value: first) => {
            testing.equal(first.status_code, 200, "first status")
            testing.equal(ka_body_text(first.body), "hello", "first body")
        }
        Result.error(problem: e) => { testing.fail("first get: " + e.message) }
    }
    when nethttp.client_get(client, server.url + "/echo") is {
        Result.ok(value: second) => { testing.equal(second.status_code, 200, "second status") }
        Result.error(problem: e) => { testing.fail("second get: " + e.message) }
    }
    when nethttp.client_post(client, server.url + "/echo", "text/plain", bytes.from_string("reused")) is {
        Result.ok(value: third) => {
            testing.equal(ka_body_text(third.body), "reused", "third body")
        }
        Result.error(problem: e) => { testing.fail("third post: " + e.message) }
    }
    testing.equal(server.connections, 1, "nethttp client reused a single HTTP/1.1 keep-alive connection")
    testing.equal(counts[0], 3, "handler served three requests")
    nethttp.client_close_idle_connections(client)
    nethttptest.server_close(server)
}

function test_http11_default_keepalive_and_connection_close() {
    let mutable counts = [0]
    let mutable server = nethttptest.new_server(ka_handler(counts))
    let port = ka_server_port(server.url)
    let stream = ka_connect(port)
    let pending = bytes.new()
    ka_send(stream, "GET /hello HTTP/1.1\r\nHost: localhost\r\n\r\n")
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "http11 first status")
            testing.equal(ka_body_text(resp.body), "hello", "http11 first body")
            let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
            testing.is_false(strings.contains(connection, "close"), "http11 response stays keep-alive by default")
        }
        Result.error(problem: e) => { testing.fail("http11 first: " + e.message) }
    }
    ka_send(stream, "GET /hello HTTP/1.1\r\nHost: localhost\r\n\r\n")
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "http11 second status")
            testing.equal(ka_body_text(resp.body), "hello", "http11 second body")
        }
        Result.error(problem: e) => { testing.fail("http11 second: " + e.message) }
    }
    testing.equal(server.connections, 1, "raw HTTP/1.1 requests shared one connection")
    ka_send(stream, "GET /close HTTP/1.1\r\nHost: localhost\r\n\r\n")
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "close status")
            testing.equal(ka_body_text(resp.body), "closing", "close body")
            let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
            testing.is_true(strings.contains(connection, "close"), "handler Connection: close reflected")
        }
        Result.error(problem: e) => { testing.fail("close response: " + e.message) }
    }
    testing.is_true(ka_is_closed(stream, pending), "server closed connection after Connection: close")
    // Open a fresh connection for request-driven close.
    let stream2 = ka_connect(port)
    let pending2 = bytes.new()
    ka_send(stream2, "GET /hello HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
    when ka_read_response(stream2, pending2, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "request close status")
            let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
            testing.is_true(strings.contains(connection, "close"), "request Connection: close reflected in response")
        }
        Result.error(problem: e) => { testing.fail("request close: " + e.message) }
    }
    testing.is_true(ka_is_closed(stream2, pending2), "server closed after request Connection: close")
    nethttptest.server_close(server)
}

function test_http10_semantics() {
    let mutable counts = [0]
    let mutable server = nethttptest.new_server(ka_handler(counts))
    let port = ka_server_port(server.url)
    // HTTP/1.0 defaults to close.
    let stream1 = ka_connect(port)
    let pending1 = bytes.new()
    ka_send(stream1, "GET /hello HTTP/1.0\r\nHost: localhost\r\n\r\n")
    when ka_read_response(stream1, pending1, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "http10 status")
            testing.equal(ka_body_text(resp.body), "hello", "http10 body")
            let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
            testing.is_true(strings.contains(connection, "close"), "http10 default response says close")
        }
        Result.error(problem: e) => { testing.fail("http10 default: " + e.message) }
    }
    testing.is_true(ka_is_closed(stream1, pending1), "http10 default closes connection")
    // HTTP/1.0 keep-alive requires explicit Connection: keep-alive.
    let stream2 = ka_connect(port)
    let pending2 = bytes.new()
    ka_send(stream2, "GET /hello HTTP/1.0\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
    when ka_read_response(stream2, pending2, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "http10 keepalive first status")
            let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
            testing.is_true(strings.contains(connection, "keep-alive"), "http10 keepalive response header")
        }
        Result.error(problem: e) => { testing.fail("http10 keepalive first: " + e.message) }
    }
    ka_send(stream2, "GET /hello HTTP/1.0\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
    when ka_read_response(stream2, pending2, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "http10 keepalive second status")
            testing.equal(ka_body_text(resp.body), "hello", "http10 keepalive second body")
        }
        Result.error(problem: e) => { testing.fail("http10 keepalive second: " + e.message) }
    }
    let _ = network.stream_close(stream2)
    nethttptest.server_close(server)
}

function test_pipelined_requests_and_body_framing() {
    let mutable counts = [0]
    let mutable server = nethttptest.new_server(ka_handler(counts))
    let port = ka_server_port(server.url)
    let stream = ka_connect(port)
    let pending = bytes.new()
    let mutable batch = new_string_builder()
    batch.append("POST /echo HTTP/1.1\r\nHost: localhost\r\nContent-Length: 5\r\n\r\nabcde")
    batch.append("GET /hello HTTP/1.1\r\nHost: localhost\r\n\r\n")
    batch.append("HEAD /head HTTP/1.1\r\nHost: localhost\r\n\r\n")
    batch.append("GET /nocontent HTTP/1.1\r\nHost: localhost\r\n\r\n")
    batch.append("GET /notmodified HTTP/1.1\r\nHost: localhost\r\n\r\n")
    batch.append("POST /echo HTTP/1.1\r\nHost: localhost\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2\r\nde\r\n0\r\n\r\n")
    batch.append("GET /chunked HTTP/1.1\r\nHost: localhost\r\n\r\n")
    batch.append("GET /close HTTP/1.1\r\nHost: localhost\r\n\r\n")
    when network.stream_write_all(stream, bytes.from_string(batch.to_string())) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("pipeline write: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "pipeline echo status")
            testing.equal(ka_body_text(resp.body), "abcde", "pipeline echo body")
        }
        Result.error(problem: e) => { testing.fail("pipeline echo: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "pipeline hello status")
            testing.equal(ka_body_text(resp.body), "hello", "pipeline hello body")
        }
        Result.error(problem: e) => { testing.fail("pipeline hello: " + e.message) }
    }
    when ka_read_response(stream, pending, true) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "pipeline head status")
            testing.equal(ka_find_header(resp.head, "Content-Length"), "5", "HEAD keeps Content-Length")
            testing.equal(bytes.length(resp.body), 0, "HEAD sends no body")
        }
        Result.error(problem: e) => { testing.fail("pipeline head: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 204, "pipeline 204 status")
            testing.equal(bytes.length(resp.body), 0, "204 sends no body")
            testing.equal(ka_find_header(resp.head, "Content-Length"), "", "204 omits Content-Length")
        }
        Result.error(problem: e) => { testing.fail("pipeline 204: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 304, "pipeline 304 status")
            testing.equal(bytes.length(resp.body), 0, "304 sends no body")
            testing.equal(ka_find_header(resp.head, "Content-Length"), "", "304 omits Content-Length")
        }
        Result.error(problem: e) => { testing.fail("pipeline 304: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "pipeline chunked request status")
            testing.equal(ka_body_text(resp.body), "abcde", "pipeline chunked request body")
        }
        Result.error(problem: e) => { testing.fail("pipeline chunked request: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "pipeline chunked status")
            testing.equal(ka_body_text(resp.body), "part1part2", "pipeline chunked body")
        }
        Result.error(problem: e) => { testing.fail("pipeline chunked: " + e.message) }
    }
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "pipeline close status")
            testing.equal(ka_body_text(resp.body), "closing", "pipeline close body")
        }
        Result.error(problem: e) => { testing.fail("pipeline close: " + e.message) }
    }
    testing.is_true(ka_is_closed(stream, pending), "pipeline closed after Connection: close")
    testing.equal(counts[0], 8, "server answered all pipelined requests")
    testing.equal(server.connections, 1, "pipelined requests used one connection")
    nethttptest.server_close(server)
}

function test_server_keep_alives_disabled() {
    let mutable counts = [0]
    let listener_result = nethttp.listen_tcp("127.0.0.1:0")
    let mutable listener = TcpListener(handle: 0, address: SocketAddress(ip: IpAddress(text: "127.0.0.1", family: IpFamily.ipv4), port: 0))
    when listener_result is {
        Result.error(problem: e) => { testing.fail("listen: " + e.message); return }
        Result.ok(value: l) => { listener = l }
    }
    let port = network.listener_address(listener).port
    let mutable server = nethttp.new_server()
    server.handler = Option.some(value: ka_handler(counts))
    nethttp.server_set_keep_alives_enabled(server, false)
    let serve_task = function () -> integer {
        let _ = nethttp.server_serve(server, listener)
        return 0
    }
    when threadx.spawn(serve_task) is {
        Result.ok(value: serve_handle) => {
            threadx.sleep(time.milliseconds(30))
            let stream = ka_connect(port)
            let pending = bytes.new()
            ka_send(stream, "GET /hello HTTP/1.1\r\nHost: localhost\r\n\r\n")
            when ka_read_response(stream, pending, false) is {
                Result.ok(value: resp) => {
                    testing.equal(resp.status, 200, "disabled keepalive status")
                    testing.equal(ka_body_text(resp.body), "hello", "disabled keepalive body")
                    let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
                    testing.is_true(strings.contains(connection, "close"), "disabled keepalives sends Connection: close")
                }
                Result.error(problem: e) => { testing.fail("disabled keepalive: " + e.message) }
            }
            testing.is_true(ka_is_closed(stream, pending), "disabled keepalives closes connection")
            let _ = nethttp.server_close(server)
            let _ = threadx.join(serve_handle)
        }
        Result.error(problem: e) => { testing.fail("serve spawn: " + e.message) }
    }
}

function ka_read_request_head(stream: TcpStream, pending: Bytes) -> boolean {
    let delimiter = bytes.from_string("\r\n\r\n")
    let mutable tries = 0
    while tries < 32 {
        when bytes.find(pending, delimiter) is {
            Option.some(value: index) => { return true }
            Option.none => { }
        }
        when network.stream_read(stream, 4096) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then { return false }
                bytes.append_bytes(pending, chunk)
            }
            Result.error(problem: e) => { return false }
        }
        tries += 1
    }
    return false
}

function test_http10_flush_is_close_delimited() {
    let mutable counts = [0]
    let mutable server = nethttptest.new_server(ka_handler(counts))
    let port = ka_server_port(server.url)
    let stream = ka_connect(port)
    let pending = bytes.new()
    ka_send(stream, "GET /chunked HTTP/1.0\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
    when ka_read_response(stream, pending, false) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status, 200, "http10 flush status")
            testing.equal(ka_body_text(resp.body), "part1part2", "http10 flush raw body")
            testing.equal(ka_find_header(resp.head, "Transfer-Encoding"), "", "http10 flush omits chunked encoding")
            let connection = strings.to_ascii_lower(ka_find_header(resp.head, "Connection"))
            testing.is_true(strings.contains(connection, "close"), "http10 flush closes connection")
        }
        Result.error(problem: e) => { testing.fail("http10 flush response: " + e.message) }
    }
    testing.is_true(ka_is_closed(stream, pending), "http10 flush connection closed after response")
    nethttptest.server_close(server)
}

function test_close_delimited_response_not_reused() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("close-delimited listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable accepts = [0]
            let mutable server_error = [""]
            let server_task = function () -> integer {
                let mutable turn = 0
                while turn < 2 {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: conn) => {
                            accepts[0] += 1
                            let stream = conn.stream
                            let pending = bytes.new()
                            let _ = network.stream_set_timeout(stream, 2000)
                            if ka_read_request_head(stream, pending) then {
                                if turn == 0 then {
                                    let _ = network.stream_write_all(stream, bytes.from_string("HTTP/1.1 200 OK\r\n\r\nclose-delimited"))
                                } else {
                                    let _ = network.stream_write_all(stream, bytes.from_string("HTTP/1.1 200 OK\r\nContent-Length: 6\r\nConnection: close\r\n\r\nsecond"))
                                }
                                threadx.sleep(time.milliseconds(10))
                            } else {
                                server_error[0] = "missing request head turn " + string(turn)
                            }
                            let _ = network.stream_close(stream)
                        }
                        Result.error(problem: e) => {
                            server_error[0] = "accept: " + e.message
                            turn = 2
                        }
                    }
                    turn += 1
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: handle) => {
                    let transport = nethttp.new_transport()
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    let base = "http://127.0.0.1:" + string(port)
                    when nethttp.client_get(client, base + "/one") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "close-delimited status")
                            testing.equal(ka_body_text(resp.body), "close-delimited", "close-delimited body")
                            testing.is_true(resp.close, "close-delimited response marked close")
                        }
                        Result.error(problem: e) => { testing.fail("close-delimited first: " + e.message) }
                    }
                    when nethttp.client_get(client, base + "/two") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "after close-delimited status")
                            testing.equal(ka_body_text(resp.body), "second", "after close-delimited body")
                        }
                        Result.error(problem: e) => { testing.fail("close-delimited second: " + e.message) }
                    }
                    testing.equal(accepts[0], 2, "close-delimited response was not reused")
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("close-delimited join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "close-delimited server error")
                }
                Result.error(problem: e) => { testing.fail("close-delimited spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function main() {
    test_client_reuses_keepalive_connection()
    test_http11_default_keepalive_and_connection_close()
    test_http10_semantics()
    test_pipelined_requests_and_body_framing()
    test_server_keep_alives_disabled()
    test_http10_flush_is_close_delimited()
    test_close_delimited_response_not_reused()
    print("nethttp_server_keepalive_test ok")
}
