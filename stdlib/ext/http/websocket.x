// X standard library: RFC 6455 WebSocket client and server framing helpers
// (module websocket)
//
// Genuine RFC 6455 implementation: opening handshake (HTTP Upgrade with
// Sec-WebSocket-Key/Accept and SHA-1 + Base64 accept-key derivation), frame
// encoding/decoding with client-to-server masking, fragment reassembly for
// data messages, control frames (close/ping/pong with automatic pong reply),
// and a blocking client connection over TcpStream.  Server helpers build the
// 101 response and parse masked client frames for local servers.  TLS
// endpoints use tls.conn_* directly (see the websocket-over-TLS comment in
// the module README/tests); this module's transport is a plain TCP stream.

module websocket

import base64
import bytes
import crypto
import errors
import network
import strings

constant WEBSOCKET_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

choice WsOpcode {
    continuation,
    text,
    binary,
    close,
    ping,
    pong,
}

choice WsMessage {
    text(value: string),
    binary(value: Bytes),
    closed(code: integer, reason: string),
}

record WsFrame {
    fin: boolean,
    opcode: integer,
    masked: boolean,
    mask: Bytes,
    payload: Bytes,
}

record WsConn {
    stream: TcpStream,
    closed: boolean,
    send_seq: integer,
}

function websocket_opcode_code(op: WsOpcode) -> integer {
    when op is {
        WsOpcode.continuation => { return 0 }
        WsOpcode.text => { return 1 }
        WsOpcode.binary => { return 2 }
        WsOpcode.close => { return 8 }
        WsOpcode.ping => { return 9 }
        WsOpcode.pong => { return 10 }
    }
}

function websocket_opcode_from_code(code: integer) -> WsOpcode {
    if code == 0 then { return WsOpcode.continuation }
    if code == 2 then { return WsOpcode.binary }
    if code == 8 then { return WsOpcode.close }
    if code == 9 then { return WsOpcode.ping }
    if code == 10 then { return WsOpcode.pong }
    return WsOpcode.text
}

// Accept key per RFC 6455 section 1.3: base64(SHA-1(key + GUID)).
function websocket_accept_key(client_key: string) -> string {
    let joined = client_key + WEBSOCKET_GUID
    let digest = crypto.sha1(bytes.from_string(joined))
    return base64.encode(digest, Base64Alphabet.standard, true)
}

// Generates a fresh random 16-byte nonce encoded as base64 for the client
// Sec-WebSocket-Key header.
function websocket_generate_key() -> Result<string, Error> {
    let random = crypto.random_bytes(16)
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: raw) => {
            return Result.ok(value: base64.encode(raw, Base64Alphabet.standard, true))
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: random key failed"))
}

function websocket_build_upgrade_request(host: string, path: string, key: string) -> string {
    let mutable target = path
    if target.length() == 0 then { target = "/" }
    let mutable out = new_string_builder()
    out.append("GET " + target + " HTTP/1.1\r\n")
    out.append("Host: " + host + "\r\n")
    out.append("Upgrade: websocket\r\n")
    out.append("Connection: Upgrade\r\n")
    out.append("Sec-WebSocket-Key: " + key + "\r\n")
    out.append("Sec-WebSocket-Version: 13\r\n\r\n")
    return out.to_string()
}

function websocket_build_handshake_response(key: string) -> string {
    let accept = websocket_accept_key(key)
    return "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + accept + "\r\n\r\n"
}

// Splits an HTTP header text into (line) entries, stripping CR/LF.
function websocket_header_lines(text: string) -> [string] {
    let mutable lines: [string] = []
    let mutable start = 0
    let mutable i = 0
    while i <= text.length() {
        if i == text.length() or text[i] == '\n' then {
            let mutable line = text[from start until i]
            if line.length() > 0 and line[line.length() - 1] == '\r' then {
                line = line[from 0 until line.length() - 1]
            }
            lines.push(line)
            start = i + 1
        }
        i += 1
    }
    return lines
}

function websocket_trim_ows(text: string) -> string {
    let mutable start = 0
    let mutable finish = text.length()
    while start < finish and (text[start] == ' ' or text[start] == '\t') { start += 1 }
    while finish > start and (text[finish - 1] == ' ' or text[finish - 1] == '\t') { finish -= 1 }
    return text[from start until finish]
}

// Returns every value for a header field (case-insensitive field name),
// ignoring the first status/request line and unfolding continuation lines.
function websocket_header_values(text: string, name: string) -> [string] {
    let lines = websocket_header_lines(text)
    let wanted = strings.to_ascii_lower(name)
    let mutable values: [string] = []
    let mutable last_is_wanted = false
    let mutable i = 1
    while i < lines.length() {
        let line = lines[i]
        if line.length() == 0 then {
            break
        }
        if line[0] == ' ' or line[0] == '\t' then {
            if last_is_wanted and values.length() > 0 then {
                let folded = websocket_trim_ows(line)
                if folded.length() > 0 then {
                    let old = values[values.length() - 1]
                    if old.length() > 0 then {
                        values[values.length() - 1] = old + " " + folded
                    } else {
                        values[values.length() - 1] = folded
                    }
                }
            }
        } else {
            last_is_wanted = false
            let colon = strings.find(line, ":")
            when colon is {
                Option.some(value: pos) => {
                    let key = strings.to_ascii_lower(line[from 0 until pos])
                    if key == wanted then {
                        last_is_wanted = true
                        values.push(websocket_trim_ows(line[from pos + 1 until line.length()]))
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    return values
}

// Checks whether a comma-separated header value contains a token
// (case-insensitive, OWS trimmed).
function websocket_header_has_token(text: string, name: string, token: string) -> boolean {
    let values = websocket_header_values(text, name)
    let wanted = strings.to_ascii_lower(token)
    let mutable i = 0
    while i < values.length() {
        let parts = strings.split(values[i], ",")
        let mutable j = 0
        while j < parts.length() {
            if strings.to_ascii_lower(websocket_trim_ows(parts[j])) == wanted then {
                return true
            }
            j += 1
        }
        i += 1
    }
    return false
}

// Extracts the Sec-WebSocket-Accept header value from a response header text.
function websocket_parse_accept_header(response_text: string) -> Option<string> {
    let values = websocket_header_values(response_text, "Sec-WebSocket-Accept")
    if values.length() == 0 then { return Option.none }
    return Option.some(value: values[0])
}

// Validates a client Sec-WebSocket-Key: base64 of exactly 16 random bytes.
function websocket_validate_key(key: string) -> boolean {
    let trimmed = websocket_trim_ows(key)
    if trimmed.length() == 0 then { return false }
    when base64.decode(trimmed, Base64Alphabet.standard, true) is {
        Result.ok(value: raw) => { return bytes.length(raw) == 16 }
        Result.error(problem: e) => { return false }
    }
    return false
}

// Verifies a Sec-WebSocket-Accept value against the client key (RFC 6455).
function websocket_verify_accept(client_key: string, accept: string) -> boolean {
    return websocket_trim_ows(accept) == websocket_accept_key(client_key)
}

function websocket_frame_header(fin: boolean, opcode: integer, payload_len: integer, mask: Bytes) -> Result<Bytes, Error> {
    if payload_len < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "websocket: negative payload length"))
    }
    let mutable has_mask = bytes.length(mask) == 4
    let out = bytes.new()
    let mutable first = opcode & 15
    if fin then { first = first | 128 }
    bytes.append(out, first)
    let mask_bit = has_mask
    let mutable second = 0
    if mask_bit then { second = second | 128 }
    if payload_len < 126 then {
        bytes.append(out, second | payload_len)
    } else if payload_len < 65536 then {
        bytes.append(out, second | 126)
        bytes.append(out, (payload_len >> 8) & 255)
        bytes.append(out, payload_len & 255)
    } else {
        bytes.append(out, second | 127)
        let mutable shift = 56
        while shift >= 0 {
            bytes.append(out, (payload_len >> shift) & 255)
            shift -= 8
        }
    }
    if mask_bit then {
        bytes.append_bytes(out, mask)
    }
    return Result.ok(value: out)
}

function websocket_mask_bytes(payload: Bytes, mask: Bytes) -> Bytes {
    let out = bytes.new(bytes.length(payload))
    let mlen = bytes.length(mask)
    let mutable i = 0
    while i < bytes.length(payload) {
        let mutable m = 0
        let idx = i % 4
        if idx < mlen then {
            m = _runtime_bytes_get(mask, idx) & 255
        }
        bytes.append(out, (_runtime_bytes_get(payload, i) & 255) ^ m)
        i += 1
    }
    return out
}

function websocket_encode_frame(opcode: integer, payload: Bytes, mask: Bytes = bytes.new()) -> Result<Bytes, Error> {
    if opcode != 0 and opcode != 1 and opcode != 2 and opcode != 8 and opcode != 9 and opcode != 10 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "websocket: unknown opcode"))
    }
    if opcode >= 8 and bytes.length(payload) > 125 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "websocket: control frame payload too large"))
    }
    let header = websocket_frame_header(true, opcode, bytes.length(payload), mask)
    let mutable head = bytes.new()
    when header is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: h) => { head = h }
    }
    let out = bytes.new()
    bytes.append_bytes(out, head)
    if bytes.length(mask) == 4 then {
        bytes.append_bytes(out, websocket_mask_bytes(payload, mask))
    } else {
        bytes.append_bytes(out, payload)
    }
    return Result.ok(value: out)
}

function websocket_encode_text_frame(text: string, mask: Bytes = bytes.new()) -> Result<Bytes, Error> {
    return websocket_encode_frame(1, bytes.from_string(text), mask)
}

function websocket_encode_binary_frame(data: Bytes, mask: Bytes = bytes.new()) -> Result<Bytes, Error> {
    return websocket_encode_frame(2, data, mask)
}

function websocket_encode_close_frame(code: integer, reason: string, mask: Bytes = bytes.new()) -> Result<Bytes, Error> {
    let payload = bytes.new()
    bytes.append(payload, (code >> 8) & 255)
    bytes.append(payload, code & 255)
    bytes.append_bytes(payload, bytes.from_string(reason))
    return websocket_encode_frame(8, payload, mask)
}

// Parses one frame from [data].  Returns Result.ok((frame, consumed)) when a
// complete frame is available; consumed == 0 indicates that more bytes are
// needed (truncated).  Client frames must be masked, server frames unmasked
// (RFC 6455 section 5.1).
function websocket_parse_frame(data: Bytes, expect_masked: boolean) -> Result<(WsFrame, integer), Error> {
    let total = bytes.length(data)
    if total < 2 then { return Result.ok(value: (WsFrame(fin: false, opcode: 0, masked: false, mask: bytes.new(), payload: bytes.new()), 0)) }
    let b0 = _runtime_bytes_get(data, 0) & 255
    let b1 = _runtime_bytes_get(data, 1) & 255
    if (b0 & 112) != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: reserved bits set"))
    }
    let fin = (b0 & 128) != 0
    let opcode = b0 & 15
    if opcode != 0 and opcode != 1 and opcode != 2 and opcode != 8 and opcode != 9 and opcode != 10 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: unknown opcode"))
    }
    let masked = (b1 & 128) != 0
    let length_code = b1 & 127
    if opcode >= 8 then {
        if not fin then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: fragmented control frame"))
        }
        if length_code > 125 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: control frame payload too large"))
        }
    }
    let mutable length = length_code
    let mutable pos = 2
    if length == 126 then {
        if total < pos + 2 then { return Result.ok(value: (WsFrame(fin: false, opcode: 0, masked: false, mask: bytes.new(), payload: bytes.new()), 0)) }
        length = ((_runtime_bytes_get(data, pos) & 255) << 8) | (_runtime_bytes_get(data, pos + 1) & 255)
        pos += 2
    } else if length == 127 then {
        if total < pos + 8 then { return Result.ok(value: (WsFrame(fin: false, opcode: 0, masked: false, mask: bytes.new(), payload: bytes.new()), 0)) }
        if (_runtime_bytes_get(data, pos) & 128) != 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: frame length exceeds supported range"))
        }
        length = 0
        let mutable k = 0
        while k < 8 {
            length = (length << 8) | (_runtime_bytes_get(data, pos + k) & 255)
            k += 1
        }
        pos += 8
    }
    if masked != expect_masked then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: frame masking does not match endpoint role"))
    }
    let mutable mask = bytes.new()
    if masked then {
        if total < pos + 4 then { return Result.ok(value: (WsFrame(fin: false, opcode: 0, masked: false, mask: bytes.new(), payload: bytes.new()), 0)) }
        mask = bytes.slice(data, pos, pos + 4)
        pos += 4
    }
    if total < pos + length then {
        return Result.ok(value: (WsFrame(fin: false, opcode: 0, masked: false, mask: bytes.new(), payload: bytes.new()), 0))
    }
    let mutable payload = bytes.slice(data, pos, pos + length)
    if masked then {
        payload = websocket_mask_bytes(payload, mask)
    }
    let frame = WsFrame(fin: fin, opcode: opcode, masked: masked, mask: mask, payload: payload)
    return Result.ok(value: (frame, pos + length))
}

function websocket_random_mask() -> Result<Bytes, Error> {
    let random = crypto.random_bytes(4)
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: raw) => { return Result.ok(value: raw) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: random mask failed"))
}

function websocket_stream_write_all(stream: TcpStream, data: Bytes) -> Result<unit, Error> {
    let sent = network.stream_write_all(stream, data)
    when sent is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: write failed"))
}

// Performs the client opening handshake over an established TCP stream.
function websocket_connect_stream(stream: TcpStream, host: string, path: string = "/") -> Result<WsConn, Error> {
    let key_result = websocket_generate_key()
    let mutable key = ""
    when key_result is {
        Result.ok(value: k) => { key = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let request = websocket_build_upgrade_request(host, path, key)
    let written = network.stream_write_text(stream, request)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let mutable buffer = bytes.new()
    let mutable complete = false
    let delimiter = bytes.from_string("\r\n\r\n")
    while not complete {
        let chunk = network.stream_read(stream, 4096)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "websocket: connection closed during handshake"))
                }
                bytes.append_bytes(buffer, data)
                when bytes.find(buffer, delimiter) is {
                    Option.some(value: index) => {
                        if index > 65536 then {
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: handshake response too large"))
                        }
                        complete = true
                    }
                    Option.none => { }
                }
                if bytes.length(buffer) > 131072 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: handshake response too large"))
                }
            }
        }
    }
    when bytes.find(buffer, delimiter) is {
        Option.some(value: header_end) => {
            let header_bytes = bytes.slice(buffer, 0, header_end)
            let mutable header_text = ""
            when bytes.to_string(header_bytes) is {
                Result.ok(value: t) => { header_text = t }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let response_lines = websocket_header_lines(header_text)
            if response_lines.length() == 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: empty handshake response"))
            }
            let status_parts = strings.fields(response_lines[0])
            let status_ok = status_parts.length() >= 2 and status_parts[0] == "HTTP/1.1" and status_parts[1] == "101"
            if not status_ok then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: server did not switch protocols"))
            }
            if not websocket_header_has_token(header_text, "Upgrade", "websocket") then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Upgrade header"))
            }
            if not websocket_header_has_token(header_text, "Connection", "Upgrade") then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Connection upgrade token"))
            }
            let accepts = websocket_header_values(header_text, "Sec-WebSocket-Accept")
            if accepts.length() == 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Sec-WebSocket-Accept"))
            }
            if accepts.length() > 1 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: duplicate Sec-WebSocket-Accept"))
            }
            if not websocket_verify_accept(key, accepts[0]) then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: invalid Sec-WebSocket-Accept"))
            }
            let leftover = bytes.slice(buffer, header_end + 4, bytes.length(buffer))
            let conn = WsConn(stream: stream, closed: false, send_seq: 0)
            // Leftover bytes after the 101 response belong to the first frame;
            // store them by returning through a pending buffer in the
            // higher-level reader when present.  A dedicated pending field is
            // not part of WsConn; callers that expect an immediate server
            // greeting can read with websocket_conn_read_initial.
            if bytes.length(leftover) > 0 then {
                let frame = websocket_parse_frame(leftover, false)
                when frame is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: state) => {
                        let (f, consumed) = state
                        if consumed > 0 then {
                            // Prepend by buffering in the stream is not possible;
                            // reject unexpected unsolicited frame instead.
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: unexpected data after handshake without a reader"))
                        }
                    }
                }
            }
            return Result.ok(value: conn)
        }
        Option.none => { }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "websocket: handshake failed"))
}

function websocket_dial(host: string, port: integer, path: string = "/") -> Result<WsConn, Error> {
    let resolved = network.resolve(host, port)
    let mutable addresses: [SocketAddress] = []
    when resolved is {
        Result.ok(value: list) => { addresses = list }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if addresses.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "websocket: host resolved to no addresses"))
    }
    let stream_result = network.tcp_connect(addresses[0])
    when stream_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: stream) => {
            let host_header = network.join_host_port(host, port)
            return websocket_connect_stream(stream, host_header, path)
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "websocket: connect failed"))
}

function websocket_conn_send_text(conn: WsConn, text: string) -> Result<unit, Error> {
    let mask_result = websocket_random_mask()
    let mutable mask = bytes.new()
    when mask_result is {
        Result.ok(value: m) => { mask = m }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let frame = websocket_encode_text_frame(text, mask)
    when frame is {
        Result.ok(value: data) => { return websocket_stream_write_all(conn.stream, data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: encode failed"))
}

function websocket_conn_send_binary(conn: WsConn, data: Bytes) -> Result<unit, Error> {
    let mask_result = websocket_random_mask()
    let mutable mask = bytes.new()
    when mask_result is {
        Result.ok(value: m) => { mask = m }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let frame = websocket_encode_binary_frame(data, mask)
    when frame is {
        Result.ok(value: bytes_out) => { return websocket_stream_write_all(conn.stream, bytes_out) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: encode failed"))
}

function websocket_conn_send_ping(conn: WsConn, payload: Bytes) -> Result<unit, Error> {
    let mask_result = websocket_random_mask()
    let mutable mask = bytes.new()
    when mask_result is {
        Result.ok(value: m) => { mask = m }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let frame = websocket_encode_frame(9, payload, mask)
    when frame is {
        Result.ok(value: data) => { return websocket_stream_write_all(conn.stream, data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: encode failed"))
}

function websocket_conn_close(conn: WsConn, code: integer = 1000, reason: string = "") -> Result<unit, Error> {
    let mask_result = websocket_random_mask()
    let mutable mask = bytes.new()
    when mask_result is {
        Result.ok(value: m) => { mask = m }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let frame = websocket_encode_close_frame(code, reason, mask)
    when frame is {
        Result.ok(value: data) => {
            let sent = websocket_stream_write_all(conn.stream, data)
            let closed = network.stream_close(conn.stream)
            when sent is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
            when closed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: encode failed"))
}

// Reads one complete message (reassembling fragments, answering pings with
// pongs and consuming close frames).
function websocket_conn_read(conn: WsConn, max_bytes: integer = 1048576) -> Result<WsMessage, Error> {
    let mutable buffer = bytes.new()
    let mutable message_opcode = 0
    let mutable message_data = bytes.new()
    let mutable assembling = false
    while true {
        let mutable frame_opt = Option.none
        while true {
            let parsed = websocket_parse_frame(buffer, false)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: state) => {
                    let (frame, consumed) = state
                    if consumed > 0 then {
                        buffer = bytes.slice(buffer, consumed, bytes.length(buffer))
                        frame_opt = Option.some(value: frame)
                        break
                    }
                }
            }
            if bytes.length(buffer) > max_bytes + 16 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "websocket: frame exceeds max_bytes"))
            }
            let chunk = network.stream_read(conn.stream, 8192)
            when chunk is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "websocket: connection closed while reading"))
                    }
                    bytes.append_bytes(buffer, data)
                }
            }
        }
        when frame_opt is {
            Option.some(value: frame) => {
                if frame.opcode == 9 then {
                    // ping -> reply pong with the same payload (masked).
                    let mask_result = websocket_random_mask()
                    let mutable mask = bytes.new()
                    when mask_result is {
                        Result.ok(value: m) => { mask = m }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                    let pong = websocket_encode_frame(10, frame.payload, mask)
                    when pong is {
                        Result.ok(value: data) => {
                            let sent = websocket_stream_write_all(conn.stream, data)
                            when sent is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: _) => { }
                            }
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                } else if frame.opcode == 10 then {
                    // pong: ignore unsolicited pongs
                } else if frame.opcode == 8 then {
                    let mutable code = 1005
                    let mutable reason = ""
                    if bytes.length(frame.payload) >= 2 then {
                        code = ((_runtime_bytes_get(frame.payload, 0) & 255) << 8) | (_runtime_bytes_get(frame.payload, 1) & 255)
                        if bytes.length(frame.payload) > 2 then {
                            when bytes.to_string(bytes.slice(frame.payload, 2, bytes.length(frame.payload))) is {
                                Result.ok(value: text) => { reason = text }
                                Result.error(problem: _) => { }
                            }
                        }
                    }
                    let mask_result = websocket_random_mask()
                    let mutable mask = bytes.new()
                    when mask_result is {
                        Result.ok(value: m) => { mask = m }
                        Result.error(problem: _) => { }
                    }
                    let echo = websocket_encode_close_frame(code, "", mask)
                    when echo is {
                        Result.ok(value: data) => {
                            let ignored = websocket_stream_write_all(conn.stream, data)
                        }
                        Result.error(problem: _) => { }
                    }
                    return Result.ok(value: WsMessage.closed(code: code, reason: reason))
                } else if frame.opcode == 1 or frame.opcode == 2 then {
                    if assembling then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: new data frame inside fragmented message"))
                    }
                    if frame.fin then {
                        if bytes.length(frame.payload) > max_bytes then {
                            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "websocket: message exceeds max_bytes"))
                        }
                        if frame.opcode == 1 then {
                            when bytes.to_string(frame.payload) is {
                                Result.ok(value: text) => { return Result.ok(value: WsMessage.text(value: text)) }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        }
                        return Result.ok(value: WsMessage.binary(value: frame.payload))
                    }
                    assembling = true
                    message_opcode = frame.opcode
                    message_data = bytes.new()
                    bytes.append_bytes(message_data, frame.payload)
                } else if frame.opcode == 0 then {
                    if not assembling then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: unexpected continuation frame"))
                    }
                    bytes.append_bytes(message_data, frame.payload)
                    if bytes.length(message_data) > max_bytes then {
                        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "websocket: message exceeds max_bytes"))
                    }
                    if frame.fin then {
                        assembling = false
                        if message_opcode == 1 then {
                            when bytes.to_string(message_data) is {
                                Result.ok(value: text) => { return Result.ok(value: WsMessage.text(value: text)) }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        }
                        return Result.ok(value: WsMessage.binary(value: message_data))
                    }
                } else {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: unknown opcode"))
                }
            }
            Option.none => { }
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "websocket: read loop ended"))
}

// Server-side helper: validate an incoming HTTP upgrade request text and
// build the 101 response.  Returns the response text and the client key.
function websocket_server_handshake(request_text: string) -> Result<(string, string), Error> {
    let lines = websocket_header_lines(request_text)
    if lines.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: empty upgrade request"))
    }
    let request_parts = strings.fields(lines[0])
    if request_parts.length() != 3 or request_parts[0] != "GET" or request_parts[2] != "HTTP/1.1" then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: invalid upgrade request line"))
    }
    if not strings.starts_with(request_parts[1], "/") then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: invalid upgrade request target"))
    }
    let hosts = websocket_header_values(request_text, "Host")
    if hosts.length() == 0 or websocket_trim_ows(hosts[0]).length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Host header"))
    }
    if not websocket_header_has_token(request_text, "Upgrade", "websocket") then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Upgrade header"))
    }
    if not websocket_header_has_token(request_text, "Connection", "Upgrade") then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Connection upgrade token"))
    }
    let versions = websocket_header_values(request_text, "Sec-WebSocket-Version")
    if versions.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Sec-WebSocket-Version"))
    }
    if versions.length() > 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: duplicate Sec-WebSocket-Version"))
    }
    if websocket_trim_ows(versions[0]) != "13" then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: unsupported Sec-WebSocket-Version"))
    }
    let keys = websocket_header_values(request_text, "Sec-WebSocket-Key")
    if keys.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: missing Sec-WebSocket-Key"))
    }
    if keys.length() > 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: duplicate Sec-WebSocket-Key"))
    }
    let key = websocket_trim_ows(keys[0])
    if key.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: empty Sec-WebSocket-Key"))
    }
    if not websocket_validate_key(key) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "websocket: invalid Sec-WebSocket-Key"))
    }
    return Result.ok(value: (websocket_build_handshake_response(key), key))
}
