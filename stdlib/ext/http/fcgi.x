// X standard library: Go net/http/fcgi (module fcgi)
//
// FastCGI 1.0 responder implementation: record header encoding/decoding,
// name-value pair coding, BEGIN_REQUEST/PARAMS/STDIN/STDOUT/END_REQUEST
// handling, Child ProcessEnv context storage, and Serve over a TCP listener.

module fcgi

import bytes
import cgi
import context
import errors
import http
import maps
import nethttp
import network
import strings

constant FCGI_VERSION_1 = 1
constant FCGI_TYPE_BEGIN_REQUEST = 1
constant FCGI_TYPE_ABORT_REQUEST = 2
constant FCGI_TYPE_END_REQUEST = 3
constant FCGI_TYPE_PARAMS = 4
constant FCGI_TYPE_STDIN = 5
constant FCGI_TYPE_STDOUT = 6
constant FCGI_TYPE_STDERR = 7
constant FCGI_TYPE_DATA = 8
constant FCGI_TYPE_GET_VALUES = 9
constant FCGI_TYPE_GET_VALUES_RESULT = 10
constant FCGI_TYPE_UNKNOWN_TYPE = 11
constant FCGI_FLAG_KEEP_CONN = 1
constant FCGI_ROLE_RESPONDER = 1
constant FCGI_ROLE_AUTHORIZER = 2
constant FCGI_ROLE_FILTER = 3
constant FCGI_STATUS_REQUEST_COMPLETE = 0
constant FCGI_STATUS_CANT_MULTIPLEX = 1
constant FCGI_STATUS_OVERLOADED = 2
constant FCGI_STATUS_UNKNOWN_ROLE = 3
constant FCGI_MAX_CONTENT = 65535
constant FCGI_ENV_CONTEXT_KEY = "net/http/fcgi.env"
constant FCGI_ENV_REGISTRY_KEY = "net/http/fcgi.env.registry"

record FcgiHeader {
    version: integer,
    record_type: integer,
    request_id: integer,
    content_length: integer,
    padding_length: integer,
    reserved: integer,
}

record FcgiRecord {
    header: FcgiHeader,
    content: Bytes,
    padding: Bytes,
}

record FcgiRequestState {
    request_id: integer,
    role: integer,
    flags: integer,
    keep_conn: boolean,
    params_bytes: Bytes,
    params: {string: string},
    stdin: Bytes,
}

record FcgiEnvRegistry {
    envs: {integer: {string: string}},
    next_id: integer,
}

constant FCGI_ENV_REGISTRY = FcgiEnvRegistry(envs: {}, next_id: 1)

function fcgi_err_conn_closed() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "fcgi: connection to web server closed")
}

function fcgi_err_request_aborted() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "fcgi: request aborted by web server")
}

function fcgi_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

// ------------------------------------------------------------ record coding

function fcgi_encode_header(header: FcgiHeader) -> Bytes {
    let out = bytes.new(8)
    bytes.append(out, header.version & 255)
    bytes.append(out, header.record_type & 255)
    bytes.append(out, (header.request_id >> 8) & 255)
    bytes.append(out, header.request_id & 255)
    bytes.append(out, (header.content_length >> 8) & 255)
    bytes.append(out, header.content_length & 255)
    bytes.append(out, header.padding_length & 255)
    bytes.append(out, header.reserved & 255)
    return out
}

function fcgi_decode_header(data: Bytes, offset: integer = 0) -> Result<FcgiHeader, Error> {
    let total = bytes.length(data)
    if offset < 0 or offset + 8 > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "fcgi: short header"))
    }
    let version = _runtime_bytes_get(data, offset)
    let record_type = _runtime_bytes_get(data, offset + 1)
    let request_id = (_runtime_bytes_get(data, offset + 2) << 8) | _runtime_bytes_get(data, offset + 3)
    let content_length = (_runtime_bytes_get(data, offset + 4) << 8) | _runtime_bytes_get(data, offset + 5)
    let padding_length = _runtime_bytes_get(data, offset + 6)
    let reserved = _runtime_bytes_get(data, offset + 7)
    return Result.ok(value: FcgiHeader(
        version: version,
        record_type: record_type,
        request_id: request_id,
        content_length: content_length,
        padding_length: padding_length,
        reserved: reserved))
}

function fcgi_encode_record(record_type: integer, request_id: integer, content: Bytes) -> Bytes {
    let content_length = bytes.length(content)
    let pad = (8 - (content_length % 8)) % 8
    let header = FcgiHeader(
        version: FCGI_VERSION_1,
        record_type: record_type,
        request_id: request_id,
        content_length: content_length,
        padding_length: pad,
        reserved: 0)
    let out = fcgi_encode_header(header)
    bytes.append_bytes(out, content)
    let mutable i = 0
    while i < pad {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function fcgi_parse_records(data: Bytes) -> Result<[FcgiRecord], Error> {
    let total = bytes.length(data)
    let mutable pos = 0
    let mutable out: [FcgiRecord] = []
    while pos < total {
        let header_result = fcgi_decode_header(data, pos)
        let mutable header = FcgiHeader(version: 0, record_type: 0, request_id: 0, content_length: 0, padding_length: 0, reserved: 0)
        when header_result is {
            Result.ok(value: h) => { header = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if header.version != FCGI_VERSION_1 then {
            return Result.error(problem: fcgi_error("fcgi: invalid header version"))
        }
        pos += 8
        let end = pos + header.content_length
        if end > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "fcgi: short record body"))
        }
        let content = bytes.slice(data, pos, end)
        pos = end
        let pad_end = pos + header.padding_length
        let mutable padding = bytes.new(0)
        if pad_end > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "fcgi: short record padding"))
        }
        if pad_end > pos then { padding = bytes.slice(data, pos, pad_end) }
        pos = pad_end
        out.push(FcgiRecord(header: header, content: content, padding: padding))
    }
    return Result.ok(value: out)
}

// --------------------------------------------------------- name-value pairs

function fcgi_encode_size(value: integer) -> Bytes {
    let out = bytes.new(0)
    if value <= 127 then {
        bytes.append(out, value)
    } else {
        let encoded = value | (1 << 31)
        bytes.append(out, (encoded >> 24) & 255)
        bytes.append(out, (encoded >> 16) & 255)
        bytes.append(out, (encoded >> 8) & 255)
        bytes.append(out, encoded & 255)
    }
    return out
}

function fcgi_decode_size(data: Bytes, offset: integer) -> (integer, integer) {
    let total = bytes.length(data)
    if offset >= total then { return (0, 0) }
    let first = _runtime_bytes_get(data, offset)
    if (first & 128) == 0 then {
        return (first, 1)
    }
    if offset + 4 > total then { return (0, 0) }
    let mutable value = ((first & 127) << 24) | (_runtime_bytes_get(data, offset + 1) << 16)
    value = value | (_runtime_bytes_get(data, offset + 2) << 8) | _runtime_bytes_get(data, offset + 3)
    return (value, 4)
}

function fcgi_encode_pair(name: string, value: string) -> Bytes {
    let name_bytes = bytes.from_string(name)
    let value_bytes = bytes.from_string(value)
    let out = fcgi_encode_size(bytes.length(name_bytes))
    bytes.append_bytes(out, fcgi_encode_size(bytes.length(value_bytes)))
    bytes.append_bytes(out, name_bytes)
    bytes.append_bytes(out, value_bytes)
    return out
}

function fcgi_encode_pairs(pairs: {string: string}) -> Bytes {
    let out = bytes.new(0)
    let keys = maps.keys(pairs)
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        bytes.append_bytes(out, fcgi_encode_pair(key, pairs[key]))
        i += 1
    }
    return out
}

function fcgi_decode_pairs(data: Bytes) -> Result<{string: string}, Error> {
    let total = bytes.length(data)
    let mutable pairs: {string: string} = {}
    let mutable pos = 0
    while pos < total {
        let (name_len, name_size_bytes) = fcgi_decode_size(data, pos)
        if name_size_bytes == 0 then {
            return Result.error(problem: fcgi_error("fcgi: malformed parameter name size"))
        }
        pos += name_size_bytes
        let (value_len, value_size_bytes) = fcgi_decode_size(data, pos)
        if value_size_bytes == 0 then {
            return Result.error(problem: fcgi_error("fcgi: malformed parameter value size"))
        }
        pos += value_size_bytes
        if name_len < 0 or value_len < 0 or pos + name_len + value_len > total then {
            return Result.error(problem: fcgi_error("fcgi: truncated name-value pair"))
        }
        when bytes.to_string(bytes.slice(data, pos, pos + name_len)) is {
            Result.ok(value: name) => {
                pos += name_len
                when bytes.to_string(bytes.slice(data, pos, pos + value_len)) is {
                    Result.ok(value: value) => {
                        pairs[name] = value
                        pos += value_len
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: pairs)
}

// ------------------------------------------------------------ stream helpers

function fcgi_env_registry_put(mutable registry: FcgiEnvRegistry, env: {string: string}) -> integer {
    let id = registry.next_id
    registry.next_id = id + 1
    registry.envs[id] = env
    return id
}

function fcgi_register_env(env: {string: string}) -> integer {
    return fcgi_env_registry_put(FCGI_ENV_REGISTRY, env)
}

function fcgi_lookup_env(id: integer) -> Option<{string: string}> {
    if id in FCGI_ENV_REGISTRY.envs then {
        return Option.some(value: FCGI_ENV_REGISTRY.envs[id])
    }
    return Option.none
}

function fcgi_with_process_env(ctx: Context, env: {string: string}) -> Context {
    let id = fcgi_register_env(env)
    return context.with_value(ctx, FCGI_ENV_CONTEXT_KEY, context.integer_value(id))
}

function fcgi_process_env(req: NethttpRequest) -> {string: string} {
    let found = context.value(req.context, FCGI_ENV_CONTEXT_KEY)
    let mutable env: {string: string} = {}
    when found is {
        Option.some(value: stored) => {
            if stored.kind == "integer" then {
                when fcgi_lookup_env(stored.integer_value) is {
                    Option.some(value: value) => { env = value }
                    Option.none => { }
                }
            }
        }
        Option.none => { }
    }
    return env
}

function fcgi_filter_env(params: {string: string}) -> {string: string} {
    let mutable out: {string: string} = {}
    let keys = maps.keys(params)
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        let mutable excluded = false
        if key == "CONTENT_LENGTH" or key == "CONTENT_TYPE" or key == "HTTPS" then { excluded = true }
        if key == "PATH_INFO" or key == "QUERY_STRING" or key == "REMOTE_ADDR" then { excluded = true }
        if key == "REMOTE_HOST" or key == "REMOTE_PORT" or key == "REQUEST_METHOD" then { excluded = true }
        if key == "REQUEST_URI" or key == "SCRIPT_NAME" or key == "SERVER_PROTOCOL" then { excluded = true }
        if strings.starts_with(key, "HTTP_") then { excluded = true }
        if not excluded then {
            out[key] = params[key]
        }
        i += 1
    }
    return out
}

function fcgi_write_all(stream: TcpStream, data: Bytes) -> Result<unit, Error> {
    when network.stream_write_all(stream, data) is {
        Result.ok(value: count) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function fcgi_write_record(stream: TcpStream, record_type: integer, request_id: integer, content: Bytes) -> Result<unit, Error> {
    let encoded = fcgi_encode_record(record_type, request_id, content)
    return fcgi_write_all(stream, encoded)
}

function fcgi_write_stream_records(stream: TcpStream, record_type: integer, request_id: integer, content: Bytes) -> Result<unit, Error> {
    let total = bytes.length(content)
    let mutable pos = 0
    while pos < total {
        let mutable end = pos + FCGI_MAX_CONTENT
        if end > total then { end = total }
        let written = fcgi_write_record(stream, record_type, request_id, bytes.slice(content, pos, end))
        when written is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        pos = end
    }
    return fcgi_write_record(stream, record_type, request_id, bytes.new(0))
}

function fcgi_write_end_request(stream: TcpStream, request_id: integer, app_status: integer, protocol_status: integer) -> Result<unit, Error> {
    let body = bytes.new(8)
    bytes.append(body, (app_status >> 24) & 255)
    bytes.append(body, (app_status >> 16) & 255)
    bytes.append(body, (app_status >> 8) & 255)
    bytes.append(body, app_status & 255)
    bytes.append(body, protocol_status & 255)
    bytes.append(body, 0)
    bytes.append(body, 0)
    bytes.append(body, 0)
    return fcgi_write_record(stream, FCGI_TYPE_END_REQUEST, request_id, body)
}

function fcgi_read_exact(stream: TcpStream, count: integer) -> Result<Bytes, Error> {
    let out = bytes.new(count)
    let mutable have = 0
    while have < count {
        let chunk_result = network.stream_read(stream, count - have)
        when chunk_result is {
            Result.ok(value: chunk) => {
                let got = bytes.length(chunk)
                if got == 0 then { break }
                bytes.append_bytes(out, chunk)
                have += got
            }
            Result.error(problem: e) => {
                if have == 0 then { return Result.error(problem: e) }
                break
            }
        }
    }
    if have < count then {
        return Result.error(problem: fcgi_err_conn_closed())
    }
    return Result.ok(value: out)
}

function fcgi_read_record(stream: TcpStream) -> Result<FcgiRecord, Error> {
    let header_bytes = fcgi_read_exact(stream, 8)
    let mutable header_data = bytes.new(0)
    when header_bytes is {
        Result.ok(value: data) => { header_data = data }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let header_result = fcgi_decode_header(header_data, 0)
    let mutable header = FcgiHeader(version: 0, record_type: 0, request_id: 0, content_length: 0, padding_length: 0, reserved: 0)
    when header_result is {
        Result.ok(value: h) => { header = h }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if header.version != FCGI_VERSION_1 then {
        return Result.error(problem: fcgi_error("fcgi: invalid header version"))
    }
    let total_body = header.content_length + header.padding_length
    let body_result = fcgi_read_exact(stream, total_body)
    let mutable body = bytes.new(0)
    when body_result is {
        Result.ok(value: data) => { body = data }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let content = bytes.slice(body, 0, header.content_length)
    let padding = bytes.slice(body, header.content_length, total_body)
    return Result.ok(value: FcgiRecord(header: header, content: content, padding: padding))
}

function fcgi_new_request_state(request_id: integer, role: integer, flags: integer) -> FcgiRequestState {
    return FcgiRequestState(
        request_id: request_id,
        role: role,
        flags: flags,
        keep_conn: (flags & FCGI_FLAG_KEEP_CONN) != 0,
        params_bytes: bytes.new(0),
        params: {},
        stdin: bytes.new(0))
}

function fcgi_build_cgi_output(resp: NethttpResponse) -> Bytes {
    let mutable out = new_string_builder()
    out.append("Status: ")
    out.append(string(resp.status_code))
    out.append(" ")
    out.append(nethttp.status_text(resp.status_code))
    out.append("\r\n")
    let mutable i = 0
    while i < resp.header.items.length() {
        let item = resp.header.items[i]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        i += 1
    }
    out.append("\r\n")
    let head = bytes.from_string(out.to_string())
    bytes.append_bytes(head, resp.body)
    return head
}

function fcgi_serve_request(stream: TcpStream, state: FcgiRequestState, handler: Option<NethttpHandler>) {
    let parsed = fcgi_decode_pairs(state.params_bytes)
    let mutable params: {string: string} = {}
    when parsed is {
        Result.ok(value: p) => { params = p }
        Result.error(problem: e) => {
            let _ = fcgi_write_end_request(stream, state.request_id, 0, FCGI_STATUS_REQUEST_COMPLETE)
            return
        }
    }
    let request_result = cgi.request_from_map_params(params)
    let mutable req = nethttp.blank_request()
    let mutable failed = false
    when request_result is {
        Result.ok(value: r) => { req = r }
        Result.error(problem: e) => {
            failed = true
            let stderr_record = fcgi_write_record(stream, FCGI_TYPE_STDERR, state.request_id, bytes.from_string(e.message))
            let _ = stderr_record
        }
    }
    let mutable writer = nethttp.new_response_writer()
    if not failed then {
        req.body = bytes.copy(state.stdin)
        let body_len = bytes.length(state.stdin)
        if req.content_length == 0 and body_len > 0 then { req.content_length = body_len }
        let snapshot = bytes.copy(state.stdin)
        req.get_body = Option.some(value: function () -> Result<Bytes, Error> {
            return Result.ok(value: bytes.copy(snapshot))
        })
        let env = fcgi_filter_env(params)
        let new_context = fcgi_with_process_env(req.context, env)
        req.context = new_context
        let mutable target = nethttp.mux_as_handler(nethttp.default_serve_mux())
        when handler is {
            Option.some(value: h) => { target = h }
            Option.none => { }
        }
        let callback = target.serve
    callback(writer, req)
    } else {
        nethttp.response_writer_write_header(writer, 500)
        let _ = nethttp.response_writer_write_string(writer, "Internal Server Error")
    }
    let resp = nethttp.response_writer_result(writer)
    let output = fcgi_build_cgi_output(resp)
    let written = fcgi_write_stream_records(stream, FCGI_TYPE_STDOUT, state.request_id, output)
    let mutable write_ok = true
    when written is {
        Result.error(problem: e) => { write_ok = false }
        Result.ok(value: _) => { }
    }
    if write_ok then {
        let ended = fcgi_write_end_request(stream, state.request_id, 0, FCGI_STATUS_REQUEST_COMPLETE)
        when ended is {
            Result.error(problem: e) => { write_ok = false }
            Result.ok(value: _) => { }
        }
    }
}

function fcgi_serve_conn(stream: TcpStream, handler: Option<NethttpHandler>) -> Result<unit, Error> {
    let mutable requests: {integer: FcgiRequestState} = {}
    while true {
        let record_result = fcgi_read_record(stream)
        let mutable rec = FcgiRecord(
            header: FcgiHeader(version: 0, record_type: 0, request_id: 0, content_length: 0, padding_length: 0, reserved: 0),
            content: bytes.new(0),
            padding: bytes.new(0))
        when record_result is {
            Result.ok(value: r) => { rec = r }
            Result.error(problem: e) => {
                if not errors.is_kind(e, ErrorKind.invalid_state) and not errors.is_kind(e, ErrorKind.io_failure) then {
                    return Result.error(problem: e)
                }
                return Result.ok(value: ())
            }
        }
        let rec_type = rec.header.record_type
        let request_id = rec.header.request_id
        if rec_type == FCGI_TYPE_BEGIN_REQUEST then {
            if request_id in requests then {
                return Result.error(problem: fcgi_error("fcgi: received ID that is already in-flight"))
            }
            if bytes.length(rec.content) != 8 then {
                return Result.error(problem: fcgi_error("fcgi: invalid begin request record"))
            }
            let role = (_runtime_bytes_get(rec.content, 0) << 8) | _runtime_bytes_get(rec.content, 1)
            let flags = _runtime_bytes_get(rec.content, 2)
            if role != FCGI_ROLE_RESPONDER then {
                let _ = fcgi_write_end_request(stream, request_id, 0, FCGI_STATUS_UNKNOWN_ROLE)
            } else {
                requests[request_id] = fcgi_new_request_state(request_id, role, flags)
            }
        } else if rec_type == FCGI_TYPE_PARAMS then {
            if request_id in requests then {
                if bytes.length(rec.content) > 0 then {
                    bytes.append_bytes(requests[request_id].params_bytes, rec.content)
                } else {
                    when fcgi_decode_pairs(requests[request_id].params_bytes) is {
                        Result.ok(value: pairs) => { requests[request_id].params = pairs }
                        Result.error(problem: e) => { }
                    }
                }
            }
        } else if rec_type == FCGI_TYPE_STDIN then {
            if request_id in requests then {
                if bytes.length(rec.content) > 0 then {
                    bytes.append_bytes(requests[request_id].stdin, rec.content)
                } else {
                    let state = requests[request_id]
                    let removed = maps.remove(requests, request_id)
                    fcgi_serve_request(stream, state, handler)
                    if not state.keep_conn then {
                        return Result.ok(value: ())
                    }
                }
            }
        } else if rec_type == FCGI_TYPE_GET_VALUES then {
            let mutable values: {string: string} = {}
            values["FCGI_MPXS_CONNS"] = "1"
            let encoded_pairs = fcgi_encode_pairs(values)
            let _ = fcgi_write_record(stream, FCGI_TYPE_GET_VALUES_RESULT, 0, encoded_pairs)
        } else if rec_type == FCGI_TYPE_ABORT_REQUEST then {
            if request_id in requests then {
                let removed = maps.remove(requests, request_id)
            }
            let _ = fcgi_write_end_request(stream, request_id, 0, FCGI_STATUS_REQUEST_COMPLETE)
        } else if rec_type == FCGI_TYPE_DATA then {
            // Filter role data is not implemented; ignore like the responder role.
        } else if rec_type != FCGI_TYPE_END_REQUEST then {
            let body = bytes.new(1)
            bytes.append(body, rec_type & 255)
            let _ = fcgi_write_record(stream, FCGI_TYPE_UNKNOWN_TYPE, 0, body)
        }
    }
    return Result.ok(value: ())
}

function fcgi_serve(listener: TcpListener, handler: Option<NethttpHandler>) -> Result<unit, Error> {
    while true {
        let accepted = network.tcp_accept(listener)
        when accepted is {
            Result.ok(value: conn) => {
                let stream = conn.stream
                let served = fcgi_serve_conn(stream, handler)
                let _ = network.stream_close(stream)
                when served is {
                    Result.error(problem: e) => {
                        let _ = e
                    }
                    Result.ok(value: _) => { }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: ())
}
