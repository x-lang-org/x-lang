// X standard library: text protocol support (module textproto)
//
// Implements line, continued-line, dot-encoded, MIME header, status-code and
// multi-line response parsing plus request/response pipelines over io handles
// or in-memory byte buffers.

module textproto

import bytes
import errors
import http
import io
import net
import network
import tls

record TextprotoError {
    code: integer,
    msg: string,
}

record TextprotoProtocolError {
    message: string,
}

record TextprotoPipeline {
    next_id: integer,
    request_id: integer,
    response_id: integer,
}

record TextprotoReader {
    r: integer,
    data: Bytes,
    pos: integer,
    unread: integer,
    stream: Option<TcpStream>,
    tls_conn: Option<TlsConn>,
}

record TextprotoWriter {
    w: integer,
    buffer: Bytes,
    stream: Option<TcpStream>,
    tls_conn: Option<TlsConn>,
}

record TextprotoConn {
    reader: TextprotoReader,
    writer: TextprotoWriter,
    pipeline: TextprotoPipeline,
    closed: boolean,
}

record TextprotoCodeLine {
    code: integer,
    continued: boolean,
    message: string,
}

record TextprotoResponse {
    code: integer,
    message: string,
}

function textproto_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function textproto_error3(code: integer, msg: string) -> Error {
    return textproto_error(string(code) + " \"" + msg + "\"")
}

function textproto_error_error(err: TextprotoError) -> string {
    let prefix = string(err.code)
    let mutable padded = prefix
    if err.code < 10 then { padded = "00" + prefix }
    if err.code >= 10 and err.code < 100 then { padded = "0" + prefix }
    return padded + " \"" + err.msg + "\""
}

function textproto_protocol_error_error(err: TextprotoProtocolError) -> string {
    return err.message
}

function textproto_is_space_byte(b: integer) -> boolean {
    return b == 32 or b == 9 or b == 10 or b == 13
}

function textproto_trim_bytes(data: Bytes) -> Bytes {
    let mutable start = 0
    let mutable end = bytes.length(data)
    while start < end and textproto_is_space_byte(_runtime_bytes_get(data, start) & 255) {
        start += 1
    }
    while end > start and textproto_is_space_byte(_runtime_bytes_get(data, end - 1) & 255) {
        end -= 1
    }
    return bytes.slice(data, start, end)
}

function textproto_trim_string(text: string) -> string {
    let mutable start = 0
    let mutable end = text.length()
    while start < end and textproto_is_space_byte(text[start] as integer) {
        start += 1
    }
    while end > start and textproto_is_space_byte(text[end - 1] as integer) {
        end -= 1
    }
    return text[from start until end]
}

function textproto_new_reader(handle: integer) -> TextprotoReader {
    let mutable empty = bytes.new()
    return TextprotoReader(r: handle, data: empty, pos: 0, unread: -1, stream: Option.none, tls_conn: Option.none)
}

function textproto_new_reader_bytes(data: Bytes) -> TextprotoReader {
    return TextprotoReader(r: -1, data: data, pos: 0, unread: -1, stream: Option.none, tls_conn: Option.none)
}

function textproto_new_reader_stream(stream: TcpStream) -> TextprotoReader {
    let mutable empty = bytes.new()
    return TextprotoReader(r: -1, data: empty, pos: 0, unread: -1, stream: Option.some(value: stream), tls_conn: Option.none)
}

function textproto_new_writer(handle: integer) -> TextprotoWriter {
    let mutable empty = bytes.new()
    return TextprotoWriter(w: handle, buffer: empty, stream: Option.none, tls_conn: Option.none)
}

function textproto_new_writer_bytes() -> TextprotoWriter {
    let mutable empty = bytes.new()
    return TextprotoWriter(w: -1, buffer: empty, stream: Option.none, tls_conn: Option.none)
}

function textproto_new_writer_stream(stream: TcpStream) -> TextprotoWriter {
    let mutable empty = bytes.new()
    return TextprotoWriter(w: -1, buffer: empty, stream: Option.some(value: stream), tls_conn: Option.none)
}

function textproto_new_reader_tls(tls_session: TlsConn) -> TextprotoReader {
    let mutable empty = bytes.new()
    return TextprotoReader(r: -1, data: empty, pos: 0, unread: -1, stream: Option.none, tls_conn: Option.some(value: tls_session))
}

function textproto_new_writer_tls(tls_session: TlsConn) -> TextprotoWriter {
    let mutable empty = bytes.new()
    return TextprotoWriter(w: -1, buffer: empty, stream: Option.none, tls_conn: Option.some(value: tls_session))
}

function textproto_new_pipeline() -> TextprotoPipeline {
    return TextprotoPipeline(next_id: 0, request_id: 0, response_id: 0)
}

function textproto_new_conn(handle: integer) -> TextprotoConn {
    return TextprotoConn(reader: textproto_new_reader(handle), writer: textproto_new_writer(handle), pipeline: textproto_new_pipeline(), closed: false)
}

function textproto_new_conn_pair(r: integer, w: integer) -> TextprotoConn {
    return TextprotoConn(reader: textproto_new_reader(r), writer: textproto_new_writer(w), pipeline: textproto_new_pipeline(), closed: false)
}

function textproto_new_conn_bytes(input: Bytes) -> TextprotoConn {
    return TextprotoConn(reader: textproto_new_reader_bytes(input), writer: textproto_new_writer_bytes(), pipeline: textproto_new_pipeline(), closed: false)
}

function textproto_new_conn_stream(stream: TcpStream) -> TextprotoConn {
    return TextprotoConn(
        reader: textproto_new_reader_stream(stream),
        writer: textproto_new_writer_stream(stream),
        pipeline: textproto_new_pipeline(),
        closed: false)
}

function textproto_new_conn_tls(tls_session: TlsConn) -> TextprotoConn {
    return TextprotoConn(
        reader: textproto_new_reader_tls(tls_session),
        writer: textproto_new_writer_tls(tls_session),
        pipeline: textproto_new_pipeline(),
        closed: false)
}

function textproto_dial(network_name: string, address: string) -> Result<TextprotoConn, Error> {
    let connected = net.dial(network_name, address)
    when connected is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: tcp_conn) => {
            return Result.ok(value: textproto_new_conn_stream(tcp_conn.stream))
        }
    }
}

function textproto_read_byte(mutable reader: TextprotoReader) -> Result<integer, Error> {
    if reader.unread >= 0 then {
        let value = reader.unread
        reader.unread = -1
        return Result.ok(value: value)
    }
    when reader.tls_conn is {
        Option.some(value: conn) => {
            let mutable tls_session = conn
            let read = tls.conn_read(tls_session, 1)
            when read is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: chunk) => {
                    if bytes.length(chunk) == 0 then {
                        return Result.ok(value: -1)
                    }
                    return Result.ok(value: _runtime_bytes_get(chunk, 0) & 255)
                }
            }
            return Result.ok(value: -1)
        }
        Option.none => { }
    }
    if reader.r < 0 then {
        when reader.stream is {
            Option.some(value: stream) => {
                let read = network.stream_read(stream, 1)
                when read is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: chunk) => {
                        if bytes.length(chunk) == 0 then {
                            return Result.ok(value: -1)
                        }
                        return Result.ok(value: _runtime_bytes_get(chunk, 0) & 255)
                    }
                }
            }
            Option.none => {
                if reader.pos < bytes.length(reader.data) then {
                    let b = _runtime_bytes_get(reader.data, reader.pos) & 255
                    reader.pos += 1
                    return Result.ok(value: b)
                }
                return Result.ok(value: -1)
            }
        }
        return Result.ok(value: -1)
    }
    let read = io.read(reader.r, 1)
    when read is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: chunk) => {
            if bytes.length(chunk) == 0 then {
                return Result.ok(value: -1)
            }
            return Result.ok(value: _runtime_bytes_get(chunk, 0) & 255)
        }
    }
    return Result.ok(value: -1)
}

function textproto_read_line_bytes(mutable reader: TextprotoReader) -> Result<Option<Bytes>, Error> {
    let out = bytes.new()
    let mutable got_data = false
    let mutable saw_terminator = false
    let mutable keep_going = true
    while keep_going {
        let next = textproto_read_byte(reader)
        when next is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: b) => {
                if b < 0 then {
                    keep_going = false
                } else if b == 10 then {
                    saw_terminator = true
                    keep_going = false
                } else if b == 13 then {
                    saw_terminator = true
                    let after = textproto_read_byte(reader)
                    when after is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: nb) => {
                            if nb >= 0 and nb != 10 then {
                                reader.unread = nb
                            }
                            keep_going = false
                        }
                    }
                } else {
                    got_data = true
                    bytes.append(out, b)
                }
            }
        }
    }
    if not got_data and bytes.length(out) == 0 and not saw_terminator then {
        return Result.ok(value: Option.none)
    }
    return Result.ok(value: Option.some(value: out))
}

function textproto_read_line(mutable reader: TextprotoReader) -> Result<Option<string>, Error> {
    let line = textproto_read_line_bytes(reader)
    when line is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opt) => {
            when opt is {
                Option.none => { return Result.ok(value: Option.none) }
                Option.some(value: raw) => {
                    let text = bytes.to_string(raw)
                    when text is {
                        Result.ok(value: s) => { return Result.ok(value: Option.some(value: s)) }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
        }
    }
    return Result.ok(value: Option.none)
}

function textproto_read_continued_line_bytes(mutable reader: TextprotoReader) -> Result<Option<Bytes>, Error> {
    let first = textproto_read_line_bytes(reader)
    let mutable result = bytes.new()
    when first is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opt) => {
            when opt is {
                Option.none => { return Result.ok(value: Option.none) }
                Option.some(value: raw) => { result = textproto_trim_bytes(raw) }
            }
        }
    }
    let mutable keep_going = true
    while keep_going {
        let next = textproto_read_byte(reader)
        when next is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: b) => {
                if b == 32 or b == 9 then {
                    let mutable ws = true
                    while ws {
                        let more = textproto_read_byte(reader)
                        when more is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: nb) => {
                                if nb < 0 then {
                                    ws = false
                                } else if nb != 32 and nb != 9 then {
                                    reader.unread = nb
                                    ws = false
                                }
                            }
                        }
                    }
                    let continued = textproto_read_line_bytes(reader)
                    when continued is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: copt) => {
                            when copt is {
                                Option.none => { return Result.error(problem: textproto_error("EOF")) }
                                Option.some(value: raw2) => {
                                    bytes.append(result, 32)
                                    bytes.append_bytes(result, textproto_trim_bytes(raw2))
                                }
                            }
                        }
                    }
                } else {
                    if b >= 0 then {
                        reader.unread = b
                    }
                    keep_going = false
                }
            }
        }
    }
    return Result.ok(value: Option.some(value: result))
}

function textproto_read_continued_line(mutable reader: TextprotoReader) -> Result<Option<string>, Error> {
    let line = textproto_read_continued_line_bytes(reader)
    when line is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opt) => {
            when opt is {
                Option.none => { return Result.ok(value: Option.none) }
                Option.some(value: raw) => {
                    let text = bytes.to_string(raw)
                    when text is {
                        Result.ok(value: s) => { return Result.ok(value: Option.some(value: s)) }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
        }
    }
    return Result.ok(value: Option.none)
}

function textproto_read_dot_lines(mutable reader: TextprotoReader) -> Result<[string], Error> {
    let mutable lines: [string] = []
    let mutable keep_going = true
    while keep_going {
        let line = textproto_read_line_bytes(reader)
        when line is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: opt) => {
                when opt is {
                    Option.none => { return Result.error(problem: textproto_error("unexpected EOF in dot block")) }
                    Option.some(value: raw) => {
                        let mutable data = raw
                        if bytes.length(data) == 1 and (_runtime_bytes_get(data, 0) & 255) == 46 then {
                            keep_going = false
                        } else {
                            if bytes.length(data) > 0 and (_runtime_bytes_get(data, 0) & 255) == 46 then {
                                data = bytes.slice(data, 1, bytes.length(data))
                            }
                            let text = bytes.to_string(data)
                            when text is {
                                Result.ok(value: s) => { lines.push(s) }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: lines)
}

function textproto_read_dot_bytes(mutable reader: TextprotoReader) -> Result<Bytes, Error> {
    let lines = textproto_read_dot_lines(reader)
    when lines is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => {
            let out = bytes.new()
            let mutable i = 0
            while i < list.length() {
                bytes.append_bytes(out, bytes.from_string(list[i]))
                bytes.append(out, 10)
                i += 1
            }
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: textproto_error("dot block failed"))
}

function textproto_reader_dot_reader(mutable reader: TextprotoReader) -> Result<Bytes, Error> {
    return textproto_read_dot_bytes(reader)
}

function textproto_find_colon(line: Bytes) -> integer {
    let mutable i = 0
    while i < bytes.length(line) {
        if (_runtime_bytes_get(line, i) & 255) == 58 then { return i }
        i += 1
    }
    return -1
}

function textproto_valid_field_byte(b: integer) -> boolean {
    if b >= 48 and b <= 57 then { return true }
    if b >= 65 and b <= 90 then { return true }
    if b >= 97 and b <= 122 then { return true }
    if b == 33 or b == 35 or b == 36 or b == 37 or b == 38 or b == 39 then { return true }
    if b == 42 or b == 43 or b == 45 or b == 46 then { return true }
    if b == 94 or b == 95 or b == 96 or b == 124 or b == 126 then { return true }
    return false
}

function textproto_valid_value_byte(b: integer) -> boolean {
    if b == 9 or b == 32 then { return true }
    if b >= 33 and b <= 126 then { return true }
    if b >= 128 and b <= 255 then { return true }
    return false
}

function textproto_bytes_debug(data: Bytes) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: s) => { return s }
        Result.error(problem: e) => { return "<binary>" }
    }
}

function textproto_canonical_mime_key(raw: Bytes) -> Result<string, Error> {
    if bytes.length(raw) == 0 then {
        return Result.error(problem: textproto_error("malformed MIME header line: empty key"))
    }
    let mutable all_token = true
    let mutable i = 0
    while i < bytes.length(raw) {
        let b = _runtime_bytes_get(raw, i) & 255
        if not textproto_valid_field_byte(b) then {
            if b == 32 then {
                all_token = false
            } else {
                return Result.error(problem: textproto_error("malformed MIME header line: " + textproto_bytes_debug(raw)))
            }
        }
        i += 1
    }
    let key_result = bytes.to_string(raw)
    let mutable key = ""
    when key_result is {
        Result.error(problem: e) => {
            return Result.error(problem: textproto_error("malformed MIME header line: " + textproto_bytes_debug(raw)))
        }
        Result.ok(value: k) => { key = k }
    }
    if not all_token then {
        return Result.ok(value: key)
    }
    let mutable out = new_string_builder()
    let mutable upper = true
    i = 0
    while i < bytes.length(raw) {
        let b = _runtime_bytes_get(raw, i) & 255
        let mutable c = b
        if upper and b >= 97 and b <= 122 then {
            c = b - 32
        } else if not upper and b >= 65 and b <= 90 then {
            c = b + 32
        }
        out.append_char(c as character)
        upper = c == 45
        i += 1
    }
    return Result.ok(value: out.to_string())
}

// Reads one logical MIME header line, using Go's ReadContinuedLine rules:
// the first physical line is trimmed; each folded continuation (a line whose
// first byte is SP/HTAB) contributes a single SP plus its trimmed content.
function textproto_read_mime_group(mutable reader: TextprotoReader, limit: integer) -> Result<Option<Bytes>, Error> {
    let first = textproto_read_line_bytes(reader)
    when first is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opt) => {
            when opt is {
                Option.none => { return Result.ok(value: Option.none) }
                Option.some(value: raw) => {
                    if bytes.length(raw) == 0 then {
                        return Result.ok(value: Option.some(value: bytes.new()))
                    }
                    if limit >= 0 and bytes.length(raw) > limit then {
                        return Result.error(problem: textproto_error("message too large"))
                    }
                    // RFC 7230 field-name must occur on the first line.
                    if textproto_find_colon(raw) < 0 then {
                        return Result.error(problem: textproto_error("malformed MIME header: missing colon: \"" + textproto_bytes_debug(raw) + "\""))
                    }
                    let group = bytes.copy(textproto_trim_bytes(raw))
                    let mutable total = bytes.length(group)
                    let mutable keep_reading = true
                    while keep_reading {
                        let peek = textproto_read_byte(reader)
                        when peek is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: b) => {
                                if b < 0 then {
                                    keep_reading = false
                                } else if b == 32 or b == 9 then {
                                    // skip all leading spaces/tabs on continuation line
                                    let mutable skipping = true
                                    while skipping {
                                        let more = textproto_read_byte(reader)
                                        when more is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: nb) => {
                                                if nb < 0 then {
                                                    skipping = false
                                                } else if nb != 32 and nb != 9 then {
                                                    reader.unread = nb
                                                    skipping = false
                                                }
                                            }
                                        }
                                    }
                                    if limit >= 0 and total + 1 >= limit then {
                                        return Result.error(problem: textproto_error("message too large"))
                                    }
                                    let cont = textproto_read_line_bytes(reader)
                                    when cont is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: copt) => {
                                            when copt is {
                                                Option.none => { return Result.error(problem: textproto_error("EOF")) }
                                                Option.some(value: raw2) => {
                                                    if limit >= 0 and bytes.length(raw2) > limit - (total + 1) then {
                                                        return Result.error(problem: textproto_error("message too large"))
                                                    }
                                                    let trimmed = textproto_trim_bytes(raw2)
                                                    bytes.append(group, 32)
                                                    bytes.append_bytes(group, trimmed)
                                                    total += 1 + bytes.length(trimmed)
                                                }
                                            }
                                        }
                                    }
                                } else {
                                    reader.unread = b
                                    keep_reading = false
                                }
                            }
                        }
                    }
                    return Result.ok(value: Option.some(value: group))
                }
            }
        }
    }
}

function textproto_read_mime_header(mutable reader: TextprotoReader, max_memory: integer = 1048576, max_headers: integer = 10000) -> Result<HttpHeaders, Error> {
    if max_memory < 0 or max_headers < 0 then {
        return Result.error(problem: textproto_error("message too large"))
    }
    let mutable headers = http.headers()
    let mutable remaining_memory = max_memory
    let mutable remaining_headers = max_headers
    // The first line cannot start with leading whitespace.
    let first_peek = textproto_read_byte(reader)
    let mutable first_b = -1
    when first_peek is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: b) => { first_b = b }
    }
    if first_b < 0 then {
        return Result.error(problem: textproto_error("EOF"))
    }
    if first_b == 32 or first_b == 9 then {
        let rest = textproto_read_line_bytes(reader)
        let mutable line_text = " "
        when rest is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: ropt) => {
                when ropt is {
                    Option.some(value: raw) => {
                        let piece = bytes.new()
                        bytes.append(piece, first_b)
                        bytes.append_bytes(piece, raw)
                        line_text = textproto_bytes_debug(piece)
                    }
                    Option.none => { line_text = string(first_b as character) }
                }
            }
        }
        return Result.error(problem: textproto_error("malformed MIME header initial line: \"" + line_text + "\""))
    }
    reader.unread = first_b
    let mutable keep_going = true
    while keep_going {
        let group_result = textproto_read_mime_group(reader, remaining_memory)
        when group_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: gopt) => {
                when gopt is {
                    Option.none => {
                        return Result.error(problem: textproto_error("EOF"))
                    }
                    Option.some(value: line_bytes) => {
                        if bytes.length(line_bytes) == 0 then {
                            keep_going = false
                        } else {
                            let colon = textproto_find_colon(line_bytes)
                            if colon < 0 then {
                                return Result.error(problem: textproto_error("malformed MIME header: missing colon: \"" + textproto_bytes_debug(line_bytes) + "\""))
                            }
                            let key_bytes = bytes.slice(line_bytes, 0, colon)
                            let val_bytes = bytes.slice(line_bytes, colon + 1, bytes.length(line_bytes))
                            let key_result = textproto_canonical_mime_key(key_bytes)
                            let mutable key = ""
                            when key_result is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: k) => { key = k }
                            }
                            let mutable vi = 0
                            while vi < bytes.length(val_bytes) {
                                let vb = _runtime_bytes_get(val_bytes, vi) & 255
                                if not textproto_valid_value_byte(vb) then {
                                    return Result.error(problem: textproto_error("malformed MIME header line: \"" + textproto_bytes_debug(line_bytes) + "\""))
                                }
                                vi += 1
                            }
                            // skip initial spaces/tabs in the value, as Go does
                            let mutable vs = 0
                            while vs < bytes.length(val_bytes) {
                                let vb = _runtime_bytes_get(val_bytes, vs) & 255
                                if vb == 32 or vb == 9 then {
                                    vs += 1
                                } else {
                                    break
                                }
                            }
                            let value_slice = bytes.slice(val_bytes, vs, bytes.length(val_bytes))
                            let value_result = bytes.to_string(value_slice)
                            let mutable value = ""
                            when value_result is {
                                Result.error(problem: e) => {
                                    return Result.error(problem: textproto_error("malformed MIME header line: \"" + textproto_bytes_debug(line_bytes) + "\""))
                                }
                                Result.ok(value: v) => { value = v }
                            }
                            remaining_headers -= 1
                            if remaining_headers < 0 then {
                                return Result.error(problem: textproto_error("message too large"))
                            }
                            let existing = http.headers_get_all(headers, key)
                            if remaining_memory >= 0 then {
                                if existing.length() == 0 then {
                                    remaining_memory -= key.length() + 200
                                }
                                remaining_memory -= value.length()
                                if remaining_memory < 0 then {
                                    return Result.error(problem: textproto_error("message too large"))
                                }
                            }
                            let added = http.headers_add(headers, key, value)
                            when added is {
                                Result.ok(value: new_headers) => { headers = new_headers }
                                Result.error(problem: e) => {
                                    // http.headers_add rejects spaces in a key, but Go's
                                    // textproto accepts a non-canonicalized key containing
                                    // spaces.  Append the validated header directly.
                                    let mutable items: [HttpHeader] = []
                                    let mutable idx = 0
                                    while idx < headers.items.length() {
                                        items.push(headers.items[idx])
                                        idx += 1
                                    }
                                    items.push(HttpHeader(name: key, value: value))
                                    headers = HttpHeaders(items: items)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: headers)
}

function textproto_parse_code_line(line: string) -> Result<TextprotoCodeLine, Error> {
    if line.length() < 4 then {
        return Result.error(problem: textproto_error("short response: \"" + line + "\""))
    }
    let sep = line[3]
    if sep != ' ' and sep != '-' then {
        return Result.error(problem: textproto_error("short response: \"" + line + "\""))
    }
    let c0 = line[0] as integer
    let c1 = line[1] as integer
    let c2 = line[2] as integer
    if c0 < 48 or c0 > 57 or c1 < 48 or c1 > 57 or c2 < 48 or c2 > 57 then {
        return Result.error(problem: textproto_error("invalid response code: \"" + line + "\""))
    }
    let code = (c0 - 48) * 100 + (c1 - 48) * 10 + (c2 - 48)
    if code < 100 then {
        return Result.error(problem: textproto_error("invalid response code: \"" + line + "\""))
    }
    let mutable message = ""
    if line.length() > 4 then { message = line[from 4 until line.length()] }
    return Result.ok(value: TextprotoCodeLine(code: code, continued: sep == '-', message: message))
}

function textproto_code_matches(code: integer, expect_code: integer) -> boolean {
    if expect_code <= 0 then { return true }
    if expect_code < 10 then { return code / 100 == expect_code }
    if expect_code < 100 then { return code / 10 == expect_code }
    if expect_code < 1000 then { return code == expect_code }
    return false
}

function textproto_read_code_line(mutable reader: TextprotoReader, expect_code: integer) -> Result<TextprotoResponse, Error> {
    let line = textproto_read_line(reader)
    when line is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opt) => {
            when opt is {
                Option.none => { return Result.error(problem: textproto_error("EOF")) }
                Option.some(value: text) => {
                    let parsed = textproto_parse_code_line(text)
                    when parsed is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: cl) => {
                            if cl.continued then {
                                return Result.error(problem: textproto_error("unexpected multi-line response: \"" + cl.message + "\""))
                            }
                            if not textproto_code_matches(cl.code, expect_code) then {
                                return Result.error(problem: textproto_error3(cl.code, cl.message))
                            }
                            return Result.ok(value: TextprotoResponse(code: cl.code, message: cl.message))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: textproto_error("read code line failed"))
}

function textproto_read_response(mutable reader: TextprotoReader, expect_code: integer) -> Result<TextprotoResponse, Error> {
    let line = textproto_read_line(reader)
    let mutable first_code = 0
    let mutable first_message = ""
    let mutable continued = false
    when line is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opt) => {
            when opt is {
                Option.none => { return Result.error(problem: textproto_error("EOF")) }
                Option.some(value: text) => {
                    let parsed = textproto_parse_code_line(text)
                    when parsed is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: cl) => {
                            first_code = cl.code
                            first_message = cl.message
                            continued = cl.continued
                        }
                    }
                }
            }
        }
    }
    if not textproto_code_matches(first_code, expect_code) then {
        return Result.error(problem: textproto_error3(first_code, first_message))
    }
    let mutable message = new_string_builder()
    message.append(first_message)
    while continued {
        let next = textproto_read_line(reader)
        when next is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: opt) => {
                when opt is {
                    Option.none => { return Result.error(problem: textproto_error("unexpected EOF in response")) }
                    Option.some(value: text) => {
                        let parsed = textproto_parse_code_line(text)
                        let mutable matched = false
                        when parsed is {
                            Result.ok(value: cl) => {
                                if cl.code == first_code then {
                                    message.append("\n")
                                    message.append(cl.message)
                                    continued = cl.continued
                                    matched = true
                                }
                            }
                            Result.error(problem: e) => { }
                        }
                        if not matched then {
                            message.append("\n")
                            message.append(text)
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: TextprotoResponse(code: first_code, message: message.to_string()))
}

function textproto_write_bytes(mutable writer: TextprotoWriter, data: Bytes) -> Result<unit, Error> {
    when writer.tls_conn is {
        Option.some(value: conn) => {
            let mutable tls_session = conn
            let written = tls.conn_write(tls_session, data)
            when written is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { return Result.ok(value: ()) }
            }
            return Result.ok(value: ())
        }
        Option.none => { }
    }
    if writer.w >= 0 then {
        return io.write_all(writer.w, data)
    }
    when writer.stream is {
        Option.some(value: stream) => {
            let written = network.stream_write_all(stream, data)
            when written is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { return Result.ok(value: ()) }
            }
        }
        Option.none => {
            bytes.append_bytes(writer.buffer, data)
            return Result.ok(value: ())
        }
    }
    return Result.ok(value: ())
}

function textproto_writer_printf_line(mutable writer: TextprotoWriter, line: string) -> Result<unit, Error> {
    let data = bytes.from_string(line)
    let result = textproto_write_bytes(writer, data)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return textproto_write_bytes(writer, bytes.from_string("\r\n"))
}

function textproto_writer_dot_writer(mutable writer: TextprotoWriter, data: Bytes) -> Result<unit, Error> {
    let out = bytes.new()
    let mutable line_start = 0
    let mutable i = 0
    let total = bytes.length(data)
    while line_start < total {
        if i == total then {
            let mutable line_end = total
            if line_end > line_start and (_runtime_bytes_get(data, line_end - 1) & 255) == 13 then {
                line_end -= 1
            }
            let line = bytes.slice(data, line_start, line_end)
            if bytes.length(line) > 0 and (_runtime_bytes_get(line, 0) & 255) == 46 then {
                bytes.append(out, 46)
            }
            bytes.append_bytes(out, line)
            bytes.append(out, 13)
            bytes.append(out, 10)
            line_start = total
        } else {
            if (_runtime_bytes_get(data, i) & 255) == 10 then {
                let mutable line_end = i
                if line_end > line_start and (_runtime_bytes_get(data, line_end - 1) & 255) == 13 then {
                    line_end -= 1
                }
                let line = bytes.slice(data, line_start, line_end)
                if bytes.length(line) > 0 and (_runtime_bytes_get(line, 0) & 255) == 46 then {
                    bytes.append(out, 46)
                }
                bytes.append_bytes(out, line)
                bytes.append(out, 13)
                bytes.append(out, 10)
                line_start = i + 1
            }
            i += 1
        }
        if i > total then { line_start = total }
    }
    bytes.append(out, 46)
    bytes.append(out, 13)
    bytes.append(out, 10)
    return textproto_write_bytes(writer, out)
}

function textproto_pipeline_next(mutable pipeline: TextprotoPipeline) -> integer {
    let id = pipeline.next_id
    pipeline.next_id += 1
    return id
}

function textproto_pipeline_start_request(mutable pipeline: TextprotoPipeline, id: integer) -> Result<unit, Error> {
    if id != pipeline.request_id then {
        return Result.error(problem: textproto_error("textproto: pipeline out of sync"))
    }
    return Result.ok(value: ())
}

function textproto_pipeline_end_request(mutable pipeline: TextprotoPipeline, id: integer) -> Result<unit, Error> {
    if id != pipeline.request_id then {
        return Result.error(problem: textproto_error("textproto: pipeline out of sync"))
    }
    pipeline.request_id += 1
    return Result.ok(value: ())
}

function textproto_pipeline_start_response(mutable pipeline: TextprotoPipeline, id: integer) -> Result<unit, Error> {
    if id != pipeline.response_id then {
        return Result.error(problem: textproto_error("textproto: pipeline out of sync"))
    }
    return Result.ok(value: ())
}

function textproto_pipeline_end_response(mutable pipeline: TextprotoPipeline, id: integer) -> Result<unit, Error> {
    if id != pipeline.response_id then {
        return Result.error(problem: textproto_error("textproto: pipeline out of sync"))
    }
    pipeline.response_id += 1
    return Result.ok(value: ())
}

function textproto_conn_next(mutable conn: TextprotoConn) -> integer {
    let mutable p = conn.pipeline
    let id = textproto_pipeline_next(p)
    conn.pipeline = p
    return id
}

function textproto_conn_start_request(mutable conn: TextprotoConn, id: integer) -> Result<unit, Error> {
    let mutable p = conn.pipeline
    let r = textproto_pipeline_start_request(p, id)
    conn.pipeline = p
    return r
}

function textproto_conn_end_request(mutable conn: TextprotoConn, id: integer) -> Result<unit, Error> {
    let mutable p = conn.pipeline
    let r = textproto_pipeline_end_request(p, id)
    conn.pipeline = p
    return r
}

function textproto_conn_start_response(mutable conn: TextprotoConn, id: integer) -> Result<unit, Error> {
    let mutable p = conn.pipeline
    let r = textproto_pipeline_start_response(p, id)
    conn.pipeline = p
    return r
}

function textproto_conn_end_response(mutable conn: TextprotoConn, id: integer) -> Result<unit, Error> {
    let mutable p = conn.pipeline
    let r = textproto_pipeline_end_response(p, id)
    conn.pipeline = p
    return r
}

function textproto_conn_close(mutable conn: TextprotoConn) -> Result<unit, Error> {
    conn.closed = true
    if conn.reader.r >= 0 then {
        let result = io.close(conn.reader.r)
        when result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { }
        }
    }
    if conn.writer.w >= 0 and conn.writer.w != conn.reader.r then {
        let result = io.close(conn.writer.w)
        when result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { }
        }
    }
    let mutable closed_handle = -1
    when conn.reader.tls_conn is {
        Option.some(value: tls_session_value) => {
            let mutable tls_session = tls_session_value
            closed_handle = tls_session.stream.handle
            let result = tls.conn_close(tls_session)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: u) => { }
            }
        }
        Option.none => { }
    }
    when conn.writer.tls_conn is {
        Option.some(value: tls_session_value) => {
            if tls_session_value.stream.handle != closed_handle then {
                let mutable tls_session = tls_session_value
                closed_handle = tls_session.stream.handle
                let result = tls.conn_close(tls_session)
                when result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: u) => { }
                }
            }
        }
        Option.none => { }
    }
    when conn.reader.stream is {
        Option.some(value: stream) => {
            closed_handle = stream.handle
            let result = network.stream_close(stream)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: u) => { }
            }
        }
        Option.none => { }
    }
    when conn.writer.stream is {
        Option.some(value: stream) => {
            if stream.handle != closed_handle then {
                let result = network.stream_close(stream)
                when result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: u) => { }
                }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: ())
}

function textproto_conn_cmd(mutable conn: TextprotoConn, line: string) -> Result<integer, Error> {
    if conn.closed then { return Result.error(problem: textproto_error("textproto: connection closed")) }
    let id = textproto_conn_next(conn)
    let started = textproto_conn_start_request(conn, id)
    when started is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable writer = conn.writer
    let written = textproto_writer_printf_line(writer, line)
    conn.writer = writer
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let ended = textproto_conn_end_request(conn, id)
    when ended is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return Result.ok(value: id)
}

function textproto_conn_printf_line(mutable conn: TextprotoConn, line: string) -> Result<unit, Error> {
    let mutable writer = conn.writer
    let result = textproto_writer_printf_line(writer, line)
    conn.writer = writer
    return result
}

function textproto_conn_read_line(mutable conn: TextprotoConn) -> Result<Option<string>, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_line(reader)
    conn.reader = reader
    return result
}

function textproto_conn_read_line_bytes(mutable conn: TextprotoConn) -> Result<Option<Bytes>, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_line_bytes(reader)
    conn.reader = reader
    return result
}

function textproto_conn_read_continued_line(mutable conn: TextprotoConn) -> Result<Option<string>, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_continued_line(reader)
    conn.reader = reader
    return result
}

function textproto_conn_read_continued_line_bytes(mutable conn: TextprotoConn) -> Result<Option<Bytes>, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_continued_line_bytes(reader)
    conn.reader = reader
    return result
}

function textproto_conn_read_code_line(mutable conn: TextprotoConn, expect_code: integer) -> Result<TextprotoResponse, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_code_line(reader, expect_code)
    conn.reader = reader
    return result
}

function textproto_conn_read_response(mutable conn: TextprotoConn, expect_code: integer) -> Result<TextprotoResponse, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_response(reader, expect_code)
    conn.reader = reader
    return result
}

function textproto_conn_read_dot_bytes(mutable conn: TextprotoConn) -> Result<Bytes, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_dot_bytes(reader)
    conn.reader = reader
    return result
}

function textproto_conn_read_dot_lines(mutable conn: TextprotoConn) -> Result<[string], Error> {
    let mutable reader = conn.reader
    let result = textproto_read_dot_lines(reader)
    conn.reader = reader
    return result
}

function textproto_conn_read_mime_header(mutable conn: TextprotoConn, max_memory: integer = 1048576, max_headers: integer = 10000) -> Result<HttpHeaders, Error> {
    let mutable reader = conn.reader
    let result = textproto_read_mime_header(reader, max_memory, max_headers)
    conn.reader = reader
    return result
}

function textproto_conn_dot_reader(mutable conn: TextprotoConn) -> Result<Bytes, Error> {
    return textproto_conn_read_dot_bytes(conn)
}

function textproto_conn_dot_writer(mutable conn: TextprotoConn, data: Bytes) -> Result<unit, Error> {
    let mutable writer = conn.writer
    let result = textproto_writer_dot_writer(writer, data)
    conn.writer = writer
    return result
}
