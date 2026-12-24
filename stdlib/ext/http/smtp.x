// X standard library: SMTP client (module smtp)
//
// Implements the Go net/smtp client surface over TCP: greeting and EHLO/HELO
// capability discovery, PLAIN and CRAM-MD5 authentication, MAIL/RCPT/DATA
// with dot-stuffing, NOOP/RSET/VRFY and QUIT.

module smtp

import base64
import bytes
import crypto
import errors
import hex
import network
import parse
import strings
import textproto
import tls

record SmtpServerInfo {
    name: string,
    tls: boolean,
    auth: [string],
}

record SmtpAuth {
    kind: string,
    identity: string,
    username: string,
    secret: string,
    host: string,
}

record SmtpClient {
    stream: TcpStream,
    host: string,
    local_name: string,
    extensions: [string],
    auth_types: [string],
    greeted: boolean,
    closed: boolean,
    tls_conn: Option<TlsConn>,
    text: Option<TextprotoConn>,
}

function smtp_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function smtp_protocol_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function smtp_is_localhost(name: string) -> boolean {
    let lower = strings.to_lower(name)
    return lower == "localhost" or lower == "127.0.0.1" or lower == "::1"
}

function smtp_plain_auth(identity: string, username: string, password: string, host: string) -> SmtpAuth {
    return SmtpAuth(kind: "PLAIN", identity: identity, username: username, secret: password, host: host)
}

function smtp_cram_md5_auth(username: string, secret: string, host: string) -> SmtpAuth {
    return SmtpAuth(kind: "CRAM-MD5", identity: "", username: username, secret: secret, host: host)
}

function smtp_auth_start(auth: SmtpAuth, server_info: SmtpServerInfo) -> Result<(string, Bytes), Error> {
    if not smtp_is_localhost(server_info.name) then {
        if not server_info.tls then {
            return Result.error(problem: smtp_error("smtp: unencrypted connection"))
        }
    }
    if not strings.equal_fold(server_info.name, auth.host) then {
        return Result.error(problem: smtp_error("smtp: wrong host name"))
    }
    if auth.kind == "PLAIN" then {
        let mutable out = bytes.new()
        if auth.identity.length() > 0 then {
            bytes.append_string(out, auth.identity)
        }
        bytes.append(out, 0)
        bytes.append_string(out, auth.username)
        bytes.append(out, 0)
        bytes.append_string(out, auth.secret)
        return Result.ok(value: ("PLAIN", out))
    }
    if auth.kind == "CRAM-MD5" then {
        return Result.ok(value: ("CRAM-MD5", bytes.new()))
    }
    return Result.error(problem: smtp_error("smtp: unsupported auth mechanism"))
}

function smtp_auth_next(auth: SmtpAuth, from_server: Bytes, more: boolean) -> Result<Bytes, Error> {
    if auth.kind == "PLAIN" then {
        if more then {
            return Result.error(problem: smtp_error("smtp: unexpected server challenge"))
        }
        return Result.ok(value: bytes.new())
    }
    if auth.kind == "CRAM-MD5" then {
        if not more then { return Result.ok(value: bytes.new()) }
        let digest = crypto.hmac_md5(bytes.from_string(auth.secret), from_server)
        let response = auth.username + " " + hex.encode(digest)
        return Result.ok(value: bytes.from_string(response))
    }
    return Result.error(problem: smtp_error("smtp: unsupported auth mechanism"))
}

function smtp_read_line(stream: TcpStream) -> Result<string, Error> {
    let mutable out = bytes.new()
    while true {
        let chunk = network.stream_read(stream, 1)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: smtp_protocol_error("smtp: unexpected EOF"))
                }
                let b = _runtime_bytes_get(data, 0) & 255
                if b == 10 then {
                    let text_result = bytes.to_string(out)
                    let mutable text = ""
                    when text_result is {
                        Result.ok(value: s) => { text = s }
                        Result.error(problem: e) => { return Result.error(problem: smtp_protocol_error("smtp: invalid response text")) }
                    }
                    if text.length() > 0 and text[text.length() - 1] == '\r' then {
                        return Result.ok(value: text[from 0 until text.length() - 1])
                    }
                    return Result.ok(value: text)
                }
                bytes.append(out, b)
            }
        }
    }
    return Result.error(problem: smtp_protocol_error("smtp: unreachable"))
}

function smtp_parse_code(line: string) -> Result<integer, Error> {
    if line.length() < 3 then {
        return Result.error(problem: smtp_protocol_error("smtp: short response line"))
    }
    let c0 = line[0] as integer
    let c1 = line[1] as integer
    let c2 = line[2] as integer
    if c0 < 48 or c0 > 57 or c1 < 48 or c1 > 57 or c2 < 48 or c2 > 57 then {
        return Result.error(problem: smtp_protocol_error("smtp: invalid response code"))
    }
    return Result.ok(value: (c0 - 48) * 100 + (c1 - 48) * 10 + (c2 - 48))
}

function smtp_read_response(stream: TcpStream) -> Result<(integer, string), Error> {
    let first_line = smtp_read_line(stream)
    let mutable line = ""
    when first_line is {
        Result.ok(value: s) => { line = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let code_result = smtp_parse_code(line)
    let mutable code = 0
    when code_result is {
        Result.ok(value: c) => { code = c }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable text = new_string_builder()
    let mutable is_first = true
    while true {
        if not is_first then { text.append_char('\n') }
        if line.length() > 4 then {
            text.append(line[from 4 until line.length()])
        }
        is_first = false
        if line.length() <= 3 or line[3] != '-' then {
            return Result.ok(value: (code, text.to_string()))
        }
        let next_line = smtp_read_line(stream)
        when next_line is {
            Result.ok(value: s) => { line = s }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if line.length() < 3 or line[from 0 until 3] != string(code) then {
            return Result.error(problem: smtp_protocol_error("smtp: mismatched multiline response code"))
        }
    }
    return Result.error(problem: smtp_protocol_error("smtp: unreachable"))
}

function smtp_expect(stream: TcpStream, wanted: integer, context: string) -> Result<string, Error> {
    let response = smtp_read_response(stream)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (code, text) = pair
            if code != wanted then {
                return Result.error(problem: smtp_protocol_error("smtp: " + string(code) + " " + text))
            }
            return Result.ok(value: text)
        }
    }
}

function smtp_expect_any(stream: TcpStream, wanted1: integer, wanted2: integer, context: string) -> Result<string, Error> {
    let response = smtp_read_response(stream)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (code, text) = pair
            if code != wanted1 and code != wanted2 then {
                return Result.error(problem: smtp_protocol_error("smtp: " + string(code) + " " + text))
            }
            return Result.ok(value: text)
        }
    }
}

function smtp_send_line(stream: TcpStream, line: string) -> Result<unit, Error> {
    let result = network.stream_write_all(stream, bytes.from_string(line + "\r\n"))
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { return Result.ok(value: ()) }
    }
}

function smtp_client_is_tls(client: SmtpClient) -> boolean {
    when client.tls_conn is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function smtp_tls_read_line(mutable conn: TlsConn) -> Result<string, Error> {
    let mutable out = bytes.new()
    while true {
        let chunk = tls.conn_read(conn, 1)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: smtp_protocol_error("smtp: unexpected EOF"))
                }
                let b = _runtime_bytes_get(data, 0) & 255
                if b == 10 then {
                    let text_result = bytes.to_string(out)
                    let mutable text = ""
                    when text_result is {
                        Result.ok(value: s) => { text = s }
                        Result.error(problem: e) => { return Result.error(problem: smtp_protocol_error("smtp: invalid response text")) }
                    }
                    if text.length() > 0 and text[text.length() - 1] == '\r' then {
                        return Result.ok(value: text[from 0 until text.length() - 1])
                    }
                    return Result.ok(value: text)
                }
                bytes.append(out, b)
            }
        }
    }
    return Result.error(problem: smtp_protocol_error("smtp: unreachable"))
}

function smtp_client_read_line(client: SmtpClient) -> Result<string, Error> {
    when client.tls_conn is {
        Option.some(value: conn) => {
            let mutable tls_session = conn
            return smtp_tls_read_line(tls_session)
        }
        Option.none => { return smtp_read_line(client.stream) }
    }
    return Result.error(problem: smtp_protocol_error("smtp: unreachable"))
}

function smtp_client_write_all(client: SmtpClient, data: Bytes) -> Result<unit, Error> {
    when client.tls_conn is {
        Option.some(value: conn) => {
            let mutable tls_session = conn
            let written = tls.conn_write(tls_session, data)
            when written is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: n) => { return Result.ok(value: ()) }
            }
        }
        Option.none => {
            let written = network.stream_write_all(client.stream, data)
            when written is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: n) => { return Result.ok(value: ()) }
            }
        }
    }
    return Result.ok(value: ())
}

function smtp_client_send_line(client: SmtpClient, line: string) -> Result<unit, Error> {
    return smtp_client_write_all(client, bytes.from_string(line + "\r\n"))
}

function smtp_close_transport(mutable client: SmtpClient) -> Result<unit, Error> {
    when client.tls_conn is {
        Option.some(value: conn) => {
            let mutable tls_session = conn
            client.tls_conn = Option.none
            return tls.conn_close(tls_session)
        }
        Option.none => { return network.stream_close(client.stream) }
    }
    return Result.ok(value: ())
}

function smtp_client_read_response(client: SmtpClient) -> Result<(integer, string), Error> {
    let first_line = smtp_client_read_line(client)
    let mutable line = ""
    when first_line is {
        Result.ok(value: s) => { line = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let code_result = smtp_parse_code(line)
    let mutable code = 0
    when code_result is {
        Result.ok(value: c) => { code = c }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable text = new_string_builder()
    let mutable is_first = true
    while true {
        if not is_first then { text.append_char('\n') }
        if line.length() > 4 then {
            text.append(line[from 4 until line.length()])
        }
        is_first = false
        if line.length() <= 3 or line[3] != '-' then {
            return Result.ok(value: (code, text.to_string()))
        }
        let next_line = smtp_client_read_line(client)
        when next_line is {
            Result.ok(value: s) => { line = s }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if line.length() < 3 or line[from 0 until 3] != string(code) then {
            return Result.error(problem: smtp_protocol_error("smtp: mismatched multiline response code"))
        }
    }
    return Result.error(problem: smtp_protocol_error("smtp: unreachable"))
}

function smtp_client_expect(client: SmtpClient, wanted: integer, context: string) -> Result<string, Error> {
    let response = smtp_client_read_response(client)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (code, text) = pair
            if code != wanted then {
                return Result.error(problem: smtp_protocol_error("smtp: " + string(code) + " " + text))
            }
            return Result.ok(value: text)
        }
    }
}

function smtp_client_expect_any(client: SmtpClient, wanted1: integer, wanted2: integer, context: string) -> Result<string, Error> {
    let response = smtp_client_read_response(client)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (code, text) = pair
            if code != wanted1 and code != wanted2 then {
                return Result.error(problem: smtp_protocol_error("smtp: " + string(code) + " " + text))
            }
            return Result.ok(value: text)
        }
    }
}

function smtp_new_client(stream: TcpStream, host: string) -> Result<SmtpClient, Error> {
    let greeting = smtp_expect(stream, 220, "greeting")
    when greeting is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { }
    }
    let mutable extensions: [string] = []
    let mutable auth_types: [string] = []
    return Result.ok(value: SmtpClient(stream: stream, host: host, local_name: "localhost", extensions: extensions, auth_types: auth_types, greeted: false, closed: false, tls_conn: Option.none, text: Option.some(value: textproto.new_conn_stream(stream))))
}

function smtp_dial(address: string) -> Result<SmtpClient, Error> {
    let colon = strings.last_index(address, ":")
    let mutable host = address
    let mutable port_text = "25"
    when colon is {
        Option.some(value: pos) => {
            host = address[from 0 until pos]
            port_text = address[from pos + 1 until address.length()]
        }
        Option.none => { }
    }
    let port_result = parse.integer(port_text)
    let mutable port = 25
    when port_result is {
        Result.ok(value: p) => { port = p }
        Result.error(problem: e) => { return Result.error(problem: smtp_protocol_error("smtp: invalid port")) }
    }
    let resolved = network.resolve(host, port)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            if addresses.length() == 0 then {
                return Result.error(problem: smtp_protocol_error("smtp: no addresses for host"))
            }
            let connected = network.tcp_connect(addresses[0])
            when connected is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: stream) => { return smtp_new_client(stream, host) }
            }
        }
    }
    return Result.error(problem: smtp_protocol_error("smtp: dial failed"))
}

function smtp_client_hello(mutable client: SmtpClient, local_name: string) -> Result<unit, Error> {
    client.local_name = local_name
    let send = smtp_client_send_line(client, "EHLO " + local_name)
    when send is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_read_response(client)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (code, text) = pair
            if code == 250 then {
                let mutable extensions: [string] = []
                let mutable auth_types: [string] = []
                let lines = strings.split(text, "\n")
                let mutable i = 0
                while i < lines.length() {
                    let line = lines[i]
                    if line.length() > 0 then {
                        extensions.push(line)
                        let upper = strings.to_upper(line)
                        if strings.starts_with(upper, "AUTH ") or strings.starts_with(upper, "AUTH=") then {
                            let rest = strings.trim(line[from 5 until line.length()])
                            let mechs = strings.fields(rest)
                            let mutable j = 0
                            while j < mechs.length() {
                                auth_types.push(strings.to_upper(mechs[j]))
                                j += 1
                            }
                        }
                    }
                    i += 1
                }
                client.extensions = extensions
                client.auth_types = auth_types
                client.greeted = true
                return Result.ok(value: ())
            }
        }
    }
    let helo = smtp_client_send_line(client, "HELO " + local_name)
    when helo is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let helo_response = smtp_client_expect(client, 250, "HELO")
    when helo_response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => {
            client.greeted = true
            return Result.ok(value: ())
        }
    }
}

function smtp_client_extension(client: SmtpClient, ext: string) -> boolean {
    let lower_ext = strings.to_lower(ext)
    let mutable i = 0
    while i < client.extensions.length() {
        let line = strings.to_lower(client.extensions[i])
        if line == lower_ext or strings.starts_with(line, lower_ext + " ") or strings.starts_with(line, lower_ext + "=") then {
            return true
        }
        i += 1
    }
    return false
}

function smtp_client_auth(mutable client: SmtpClient, auth: SmtpAuth) -> Result<unit, Error> {
    let mutable capabilities: [string] = []
    capabilities = client.auth_types
    let info = SmtpServerInfo(name: client.host, tls: smtp_client_is_tls(client), auth: capabilities)
    let start = smtp_auth_start(auth, info)
    let mutable proto = ""
    let mutable initial = bytes.new()
    when start is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (p, data) = pair
            proto = p
            initial = data
        }
    }
    if proto.length() == 0 then {
        return Result.error(problem: smtp_error("smtp: auth mechanism returned no protocol"))
    }
    let mutable command = "AUTH " + proto
    if bytes.length(initial) > 0 then {
        command = command + " " + base64.encode(initial)
    }
    let sent = smtp_client_send_line(client, command)
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable more = true
    while true {
        let response = smtp_client_read_response(client)
        let mutable code = 0
        let mutable text = ""
        when response is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (c, t) = pair
                code = c
                text = t
            }
        }
        if code == 235 then {
            return Result.ok(value: ())
        }
        if code != 334 then {
            return Result.error(problem: smtp_protocol_error("smtp: " + string(code) + " " + text))
        }
        let decoded = base64.decode(text)
        let mutable challenge = bytes.new()
        when decoded is {
            Result.ok(value: data) => { challenge = data }
            Result.error(problem: e) => { return Result.error(problem: smtp_protocol_error("smtp: invalid base64 challenge")) }
        }
        let next = smtp_auth_next(auth, challenge, more)
        let mutable reply = bytes.new()
        when next is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => { reply = data }
        }
        more = bytes.length(reply) > 0
        let encoded = base64.encode(reply)
        let sent_reply = smtp_client_send_line(client, encoded)
        when sent_reply is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { }
        }
    }
    return Result.error(problem: smtp_protocol_error("smtp: auth loop"))
}

function smtp_client_mail(mutable client: SmtpClient, sender: string) -> Result<unit, Error> {
    let mutable wrapped = "<>"
    if sender.length() > 0 then {
        if strings.starts_with(sender, "<") then { wrapped = sender } else { wrapped = "<" + sender + ">" }
    }
    let sent = smtp_client_send_line(client, "MAIL FROM:" + wrapped)
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect(client, 250, "MAIL FROM")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_rcpt(mutable client: SmtpClient, to: string) -> Result<unit, Error> {
    let wrapped = "<" + to + ">"
    let sent = smtp_client_send_line(client, "RCPT TO:" + wrapped)
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect_any(client, 250, 251, "RCPT TO")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_data_begin(mutable client: SmtpClient) -> Result<unit, Error> {
    let sent = smtp_client_send_line(client, "DATA")
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect(client, 354, "DATA")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_data_write(mutable client: SmtpClient, data: Bytes) -> Result<unit, Error> {
    let total = bytes.length(data)
    if total == 0 then { return Result.ok(value: ()) }
    let mutable out = bytes.new()
    let mutable at_line_start = true
    let mutable i = 0
    while i < total {
        let b = _runtime_bytes_get(data, i) & 255
        if at_line_start and b == 46 then {
            bytes.append(out, 46)
        }
        bytes.append(out, b)
        if b == 10 then { at_line_start = true }
        else if b != 13 then { at_line_start = false }
        i += 1
    }
    if total >= 2 and (_runtime_bytes_get(data, total - 2) & 255) == 13 and (_runtime_bytes_get(data, total - 1) & 255) == 10 then {
        // already ends with CRLF
    } else if total >= 1 and (_runtime_bytes_get(data, total - 1) & 255) == 10 then {
        // ends with bare LF; accept as line ending
    } else if total >= 1 and (_runtime_bytes_get(data, total - 1) & 255) == 13 then {
        bytes.append(out, 10)
    } else {
        bytes.append(out, 13)
        bytes.append(out, 10)
    }
    let written = smtp_client_write_all(client, out)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { return Result.ok(value: ()) }
    }
}

function smtp_client_data_end(mutable client: SmtpClient) -> Result<unit, Error> {
    let sent = smtp_client_send_line(client, ".")
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect(client, 250, "DATA end")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_noop(mutable client: SmtpClient) -> Result<unit, Error> {
    let sent = smtp_client_send_line(client, "NOOP")
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect(client, 250, "NOOP")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_reset(mutable client: SmtpClient) -> Result<unit, Error> {
    let sent = smtp_client_send_line(client, "RSET")
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect(client, 250, "RSET")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_verify(mutable client: SmtpClient, address: string) -> Result<unit, Error> {
    let sent = smtp_client_send_line(client, "VRFY " + address)
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_read_response(client)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (code, text) = pair
            if code == 250 or code == 251 or code == 252 then {
                return Result.ok(value: ())
            }
            return Result.error(problem: smtp_protocol_error("smtp: " + string(code) + " " + text))
        }
    }
}

function smtp_client_quit(mutable client: SmtpClient) -> Result<unit, Error> {
    let sent = smtp_client_send_line(client, "QUIT")
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let response = smtp_client_expect(client, 221, "QUIT")
    client.closed = true
    smtp_close_transport(client)
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return Result.ok(value: ()) }
    }
}

function smtp_client_close(mutable client: SmtpClient) -> Result<unit, Error> {
    client.closed = true
    return smtp_close_transport(client)
}

function smtp_client_start_tls(mutable client: SmtpClient, config: TlsConfig) -> Result<unit, Error> {
    if smtp_client_is_tls(client) then {
        return Result.error(problem: smtp_error("smtp: TLS is already active"))
    }
    if not client.greeted then {
        let hello = smtp_client_hello(client, client.local_name)
        when hello is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    if not smtp_client_extension(client, "STARTTLS") then {
        return Result.error(problem: smtp_error("smtp: server doesn't support STARTTLS"))
    }
    let sent = smtp_client_send_line(client, "STARTTLS")
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let response = smtp_client_expect(client, 220, "STARTTLS")
    when response is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let handed = tls.client(client.stream, config)
    when handed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: tls_session) => {
            client.tls_conn = Option.some(value: tls_session)
            client.text = Option.some(value: textproto.new_conn_tls(tls_session))
            let mutable no_ext: [string] = []
            let mutable no_auth: [string] = []
            client.extensions = no_ext
            client.auth_types = no_auth
            client.greeted = false
            return Result.ok(value: ())
        }
    }
    return Result.error(problem: smtp_error("smtp: STARTTLS failed"))
}

function smtp_client_tls_connection_state(client: SmtpClient) -> Option<TlsConnectionState> {
    when client.tls_conn is {
        Option.some(value: conn) => {
            return Option.some(value: tls.conn_connection_state(conn))
        }
        Option.none => { return Option.none }
    }
    return Option.none
}

function smtp_send_mail_with_client(mutable client: SmtpClient, auth: Option<SmtpAuth>, sender: string, to: [string], msg: Bytes) -> Result<unit, Error> {
    let hello = smtp_client_hello(client, "localhost")
    when hello is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if smtp_client_extension(client, "STARTTLS") then {
        let config = tls.default_config(client.host)
        let started = smtp_client_start_tls(client, config)
        when started is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        let hello_tls = smtp_client_hello(client, "localhost")
        when hello_tls is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    when auth is {
        Option.some(value: credentials) => {
            if not smtp_client_extension(client, "AUTH") then {
                return Result.error(problem: smtp_error("smtp: server doesn't support AUTH"))
            }
            let authenticated = smtp_client_auth(client, credentials)
            when authenticated is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        Option.none => { }
    }
    let mail = smtp_client_mail(client, sender)
    when mail is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let mutable i = 0
    while i < to.length() {
        let rcpt = smtp_client_rcpt(client, to[i])
        when rcpt is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        i += 1
    }
    let begun = smtp_client_data_begin(client)
    when begun is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let written = smtp_client_data_write(client, msg)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let ended = smtp_client_data_end(client)
    when ended is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: ())
}

function smtp_send_mail(addr: string, auth: Option<SmtpAuth>, sender: string, to: [string], msg: Bytes) -> Result<unit, Error> {
    let dialed = smtp_dial(addr)
    when dialed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: client_value) => {
            let mutable client = client_value
            let sent = smtp_send_mail_with_client(client, auth, sender, to, msg)
            when sent is {
                Result.error(problem: e) => {
                    smtp_client_close(client)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => {
                    return smtp_client_quit(client)
                }
            }
        }
    }
    return Result.error(problem: smtp_error("smtp: send failed"))
}
