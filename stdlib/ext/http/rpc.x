// X standard library: Go-style net/rpc server/client over JSON-RPC 1.0 framing
//
// Implements the net/rpc API surface: Server registry and dispatch, Client
// synchronous Call and asynchronous Go, Call/Request/Response records, codec
// interfaces (modelled by concrete JSON stream codecs), DefaultServer and
// DefaultRPCPath constants, TCP and HTTP CONNECT dialing, and the net/rpc/jsonrpc
// wire format (request: method/params/id; response: id/result/error).

module rpc

import bytes
import errors
import json
import net
import network
import strings
import sync
import threadx

constant RPC_DEFAULT_RPC_PATH = "/_goRPC_"
constant RPC_DEFAULT_DEBUG_PATH = "/debug/rpc"
constant RPC_ERR_SHUTDOWN_TEXT = "connection is shut down"

alias RpcServerError = string

record RpcRequest {
    service_method: string,
    seq: integer,
}

record RpcResponse {
    service_method: string,
    seq: integer,
    error: string,
}

record RpcCall {
    service_method: string,
    args: JsonValue,
    reply: JsonValue,
    error: string,
    done: [boolean],
    reply_slot: [JsonValue],
    error_slot: [string],
    seq: integer,
}

record RpcMethodEntry {
    name: string,
    handler: function(JsonValue) -> Result<JsonValue, string>,
}

record RpcServer {
    methods: [RpcMethodEntry],
}

record RpcClient {
    stream: TcpStream,
    next_seq: [integer],
    closed: [boolean],
    lock: [SyncMutex],
}

record RpcStreamCodec {
    reader: RpcStreamReader,
    stream: TcpStream,
}

record RpcStreamReader {
    stream: TcpStream,
    buffer: Bytes,
}

record RpcHTTPHandler {
    server: RpcServer,
    path: string,
    debug_path: string,
}

interface ClientCodec {
    function close() -> Result<unit, Error>,
    function read_response_body(reply: JsonValue) -> Result<JsonValue, Error>,
    function read_response_header(resp: RpcResponse) -> Result<RpcResponse, Error>,
    function write_request(req: RpcRequest, body: JsonValue) -> Result<unit, Error>,
}

interface ServerCodec {
    function close() -> Result<unit, Error>,
    function read_request_body() -> Result<JsonValue, Error>,
    function read_request_header() -> Result<Option<RpcRequest>, Error>,
    function write_response(resp: RpcResponse, reply: JsonValue) -> Result<unit, Error>,
}

constant RPC_DEFAULT_SERVER = RpcServer(methods: [])

function rpc_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function rpc_err_shutdown() -> Error {
    return rpc_error(RPC_ERR_SHUTDOWN_TEXT)
}

function rpc_default_server() -> RpcServer {
    return RPC_DEFAULT_SERVER
}

function rpc_default_rpc_path() -> string {
    return RPC_DEFAULT_RPC_PATH
}

function rpc_default_debug_path() -> string {
    return RPC_DEFAULT_DEBUG_PATH
}

// --------------------------------------------------------------- JSON helpers

function rpc_json_int(value: integer) -> JsonValue {
    return JsonValue.json_number(value: JsonNumber(text: string(value)))
}

function rpc_json_field(name: string, value: JsonValue) -> JsonField {
    return JsonField(name: name, value: value)
}

function rpc_json_object(fields: [JsonField]) -> JsonValue {
    return JsonValue.json_object(fields: fields)
}

function rpc_json_string_or_empty(value: JsonValue) -> string {
    when value is {
        JsonValue.json_string(value: text) => { return text }
        JsonValue.json_object(fields: fields) => {
            let mutable i = 0
            while i < fields.length() {
                if fields[i].name == "message" or fields[i].name == "error" then {
                    return rpc_json_string_or_empty(fields[i].value)
                }
                i += 1
            }
            return json.stringify(value)
        }
        JsonValue.json_null => { return "" }
        _ => { return json.stringify(value) }
    }
    return ""
}

function rpc_encode_request_json(method: string, seq: integer, body: JsonValue) -> string {
    let mutable params: [JsonValue] = []
    if not json.is_null(body) then { params.push(body) }
    let fields = [
        rpc_json_field("method", JsonValue.json_string(value: method)),
        rpc_json_field("params", JsonValue.json_array(items: params)),
        rpc_json_field("id", rpc_json_int(seq)),
    ]
    return json.stringify(rpc_json_object(fields))
}

function rpc_encode_response_json(seq: integer, reply: JsonValue, error_text: string) -> string {
    let mutable result_value = reply
    let mutable error_value = JsonValue.json_null
    if error_text.length() > 0 then {
        result_value = JsonValue.json_null
        error_value = JsonValue.json_string(value: error_text)
    }
    let fields = [
        rpc_json_field("id", rpc_json_int(seq)),
        rpc_json_field("result", result_value),
        rpc_json_field("error", error_value),
    ]
    return json.stringify(rpc_json_object(fields))
}

function rpc_json_get_string(value: JsonValue, name: string) -> Result<string, Error> {
    when json.object_get(value, name) is {
        Option.some(value: field_value) => {
            when field_value is {
                JsonValue.json_string(value: text) => { return Result.ok(value: text) }
                JsonValue.json_null => { return Result.ok(value: "") }
                _ => { return Result.ok(value: rpc_json_string_or_empty(field_value)) }
            }
        }
        Option.none => { return Result.ok(value: "") }
    }
    return Result.ok(value: "")
}

function rpc_json_get_int(value: JsonValue, name: string, default_value: integer) -> Result<integer, Error> {
    when json.object_get(value, name) is {
        Option.some(value: field_value) => {
            when field_value is {
                JsonValue.json_number(value: number) => {
                    return json.number_to_integer(number)
                }
                JsonValue.json_null => { return Result.ok(value: default_value) }
                _ => { return Result.error(problem: rpc_error("rpc: invalid JSON number field " + name)) }
            }
        }
        Option.none => { return Result.ok(value: default_value) }
    }
    return Result.ok(value: default_value)
}

function rpc_decode_request_json(text: string) -> Result<(RpcRequest, JsonValue), Error> {
    let parsed = json.parse(text)
    let mutable value = JsonValue.json_null
    when parsed is {
        Result.ok(value: v) => { value = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let method_result = rpc_json_get_string(value, "method")
    let mutable method = ""
    when method_result is {
        Result.ok(value: m) => { method = m }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let seq_result = rpc_json_get_int(value, "id", 0)
    let mutable seq = 0
    when seq_result is {
        Result.ok(value: s) => { seq = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable body = JsonValue.json_null
    when json.object_get(value, "params") is {
        Option.some(value: params_value) => {
            when params_value is {
                JsonValue.json_array(items: items) => {
                    if items.length() > 0 then { body = items[0] }
                }
                _ => { body = params_value }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: (RpcRequest(service_method: method, seq: seq), body))
}

function rpc_decode_response_json(text: string) -> Result<(RpcResponse, JsonValue, string), Error> {
    let parsed = json.parse(text)
    let mutable value = JsonValue.json_null
    when parsed is {
        Result.ok(value: v) => { value = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let seq_result = rpc_json_get_int(value, "id", 0)
    let mutable seq = 0
    when seq_result is {
        Result.ok(value: s) => { seq = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable error_text = ""
    when json.object_get(value, "error") is {
        Option.some(value: err_value) => {
            error_text = rpc_json_string_or_empty(err_value)
        }
        Option.none => { }
    }
    let mutable reply = JsonValue.json_null
    when json.object_get(value, "result") is {
        Option.some(value: result_value) => { reply = result_value }
        Option.none => { }
    }
    return Result.ok(value: (RpcResponse(service_method: "", seq: seq, error: error_text), reply, error_text))
}

// ---------------------------------------------------------- stream JSON frame

function rpc_reader_new(stream: TcpStream) -> RpcStreamReader {
    let mutable buffer = bytes.new()
    return RpcStreamReader(stream: stream, buffer: buffer)
}

function rpc_message_end(buffer: Bytes, start: integer) -> integer {
    let n = bytes.length(buffer)
    let mutable depth = 0
    let mutable in_string = false
    let mutable escaped = false
    let mutable started = false
    let mutable root_string = false
    let mutable i = start
    while i < n {
        let ch = _runtime_bytes_get(buffer, i) & 255
        let ws = ch == 32 or ch == 9 or ch == 10 or ch == 13
        if in_string then {
            if escaped then { escaped = false }
            else if ch == 92 then { escaped = true }
            else if ch == 34 then {
                in_string = false
                if depth == 0 and started and root_string then { return i + 1 }
            }
        } else if ch == 34 then {
            if not started then {
                started = true
                root_string = true
            }
            in_string = true
        } else if ch == 123 or ch == 91 then {
            if not started then { started = true }
            depth += 1
        } else if ch == 125 or ch == 93 then {
            depth -= 1
            if depth == 0 then { return i + 1 }
        } else if ws then {
            if started and depth == 0 then { return i }
        } else if not started then {
            started = true
        }
        i += 1
    }
    if started and depth == 0 and not in_string then { return n }
    return -1
}

function rpc_trim_leading_ws(buffer: Bytes) -> integer {
    let n = bytes.length(buffer)
    let mutable i = 0
    while i < n {
        let ch = _runtime_bytes_get(buffer, i) & 255
        if ch != 32 and ch != 9 and ch != 10 and ch != 13 then { return i }
        i += 1
    }
    return n
}

function rpc_reader_drop_prefix(mutable reader: RpcStreamReader, count: integer) {
    let n = bytes.length(reader.buffer)
    if count >= n then {
        reader.buffer = bytes.new()
    } else {
        reader.buffer = bytes.slice(reader.buffer, count, n)
    }
}

// Reads the next complete JSON value from the stream. Returns Option.none on
// EOF before any value bytes were received.
function rpc_reader_next_message(mutable reader: RpcStreamReader) -> Result<Option<string>, Error> {
    while true {
        let skip = rpc_trim_leading_ws(reader.buffer)
        if skip > 0 then { rpc_reader_drop_prefix(reader, skip) }
        if bytes.length(reader.buffer) > 0 then {
            let end_index = rpc_message_end(reader.buffer, 0)
            if end_index > 0 then {
                let frame = bytes.slice(reader.buffer, 0, end_index)
                rpc_reader_drop_prefix(reader, end_index)
                when bytes.to_string(frame) is {
                    Result.ok(value: text) => { return Result.ok(value: Option.some(value: text)) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
        let chunk = network.stream_read(reader.stream, 4096)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    if bytes.length(reader.buffer) == 0 then {
                        return Result.ok(value: Option.none)
                    }
                    return Result.error(problem: rpc_error("rpc: unexpected EOF in JSON message"))
                }
                bytes.append_bytes(reader.buffer, data)
            }
        }
    }
    return Result.ok(value: Option.none)
}

function rpc_write_text(stream: TcpStream, text: string) -> Result<unit, Error> {
    let mutable payload = bytes.from_string(text)
    bytes.append(payload, 10)
    let written = network.stream_write_all(stream, payload)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

// ----------------------------------------------------------- server dispatch

function rpc_new_server() -> RpcServer {
    return RpcServer(methods: [])
}

function rpc_server_register_name(mutable server: RpcServer, name: string, handler: function(JsonValue) -> Result<JsonValue, string>) {
    let mutable i = 0
    while i < server.methods.length() {
        if server.methods[i].name == name then {
            server.methods[i] = RpcMethodEntry(name: name, handler: handler)
            return
        }
        i += 1
    }
    server.methods.push(RpcMethodEntry(name: name, handler: handler))
}

function rpc_register_name(mutable server: RpcServer, name: string, handler: function(JsonValue) -> Result<JsonValue, string>) {
    rpc_server_register_name(server, name, handler)
}

function rpc_register(name: string, handler: function(JsonValue) -> Result<JsonValue, string>) {
    rpc_server_register_name(RPC_DEFAULT_SERVER, name, handler)
}

function rpc_server_find(server: RpcServer, name: string) -> Option<function(JsonValue) -> Result<JsonValue, string>> {
    let mutable i = 0
    while i < server.methods.length() {
        if server.methods[i].name == name then {
            return Option.some(value: server.methods[i].handler)
        }
        i += 1
    }
    return Option.none
}

function rpc_server_dispatch(server: RpcServer, request: RpcRequest, body: JsonValue) -> Result<JsonValue, string> {
    let found = rpc_server_find(server, request.service_method)
    when found is {
        Option.some(value: handler) => { return handler(body) }
        Option.none => {
            return Result.error("rpc: can't find service " + request.service_method)
        }
    }
    return Result.error("rpc: can't find service " + request.service_method)
}

function rpc_server_serve_request(server: RpcServer, request_text: string) -> string {
    let decoded = rpc_decode_request_json(request_text)
    let mutable request = RpcRequest(service_method: "", seq: 0)
    let mutable body = JsonValue.json_null
    when decoded is {
        Result.ok(value: pair) => {
            let (request_value, body_value) = pair
            request = request_value
            body = body_value
        }
        Result.error(problem: e) => {
            return rpc_encode_response_json(0, JsonValue.json_null, e.message)
        }
    }
    let outcome = rpc_server_dispatch(server, request, body)
    when outcome is {
        Result.ok(value: reply) => { return rpc_encode_response_json(request.seq, reply, "") }
        Result.error(problem: message) => { return rpc_encode_response_json(request.seq, JsonValue.json_null, message) }
    }
    return rpc_encode_response_json(request.seq, JsonValue.json_null, "rpc: internal error")
}

function rpc_serve_request(server: RpcServer, request_text: string) -> string {
    return rpc_server_serve_request(server, request_text)
}

function rpc_serve_codec(server: RpcServer, stream: TcpStream) -> Result<unit, Error> {
    let mutable reader = rpc_reader_new(stream)
    while true {
        let next = rpc_reader_next_message(reader)
        let mutable stop = false
        when next is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: maybe_text) => {
                when maybe_text is {
                    Option.none => { stop = true }
                    Option.some(value: text) => {
                        let response_text = rpc_server_serve_request(server, text)
                        let written = rpc_write_text(stream, response_text)
                        when written is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: _) => { }
                        }
                    }
                }
            }
        }
        if stop then { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

function rpc_serve_conn(server: RpcServer, stream: TcpStream) -> Result<unit, Error> {
    return rpc_serve_codec(server, stream)
}

function rpc_accept(server: RpcServer, listener: TcpListener) -> Result<unit, Error> {
    while true {
        let accepted = network.tcp_accept(listener)
        when accepted is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: conn) => {
                let served = rpc_serve_conn(server, conn.stream)
                network.stream_close(conn.stream)
                when served is {
                    Result.error(problem: _) => { }
                    Result.ok(value: _) => { }
                }
            }
        }
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------- HTTP handling

function rpc_handle_http(server: RpcServer) -> RpcHTTPHandler {
    return RpcHTTPHandler(server: server, path: RPC_DEFAULT_RPC_PATH, debug_path: RPC_DEFAULT_DEBUG_PATH)
}

function rpc_server_handle_http(server: RpcServer) -> RpcHTTPHandler {
    return rpc_handle_http(server)
}

// Handles one HTTP request for the RPC paths. Returns (status, body).
function rpc_http_handler_serve_http(handler: RpcHTTPHandler, method: string, path: string, body: string) -> Result<(integer, string), Error> {
    if path == handler.debug_path then {
        let mutable out = "rpc debug path\n"
        let mutable i = 0
        while i < handler.server.methods.length() {
            out = out + handler.server.methods[i].name + "\n"
            i += 1
        }
        return Result.ok(value: (200, out))
    }
    if path != handler.path then {
        return Result.ok(value: (404, "404 page not found\n"))
    }
    if method != "POST" then {
        return Result.ok(value: (405, "rpc: method not allowed\n"))
    }
    let response_text = rpc_server_serve_request(handler.server, body)
    return Result.ok(value: (200, response_text))
}

function rpc_server_serve_http(server: RpcServer, method: string, path: string, body: string) -> Result<(integer, string), Error> {
    let handler = rpc_handle_http(server)
    return rpc_http_handler_serve_http(handler, method, path, body)
}

// ------------------------------------------------------------------- client

function rpc_new_client(stream: TcpStream) -> RpcClient {
    let mutable seq_slot: [integer] = [0]
    let mutable closed_slot: [boolean] = [false]
    let mutable lock_slot: [SyncMutex] = [sync.mutex()]
    return RpcClient(stream: stream, next_seq: seq_slot, closed: closed_slot, lock: lock_slot)
}

function rpc_new_client_with_codec(stream: TcpStream) -> RpcClient {
    return rpc_new_client(stream)
}

function rpc_dial(network_name: string, address: string) -> Result<RpcClient, Error> {
    when net.dial(network_name, address) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: conn) => { return Result.ok(value: rpc_new_client(conn.stream)) }
    }
    return Result.error(problem: rpc_error("rpc: dial failed"))
}

function rpc_client_close(mutable client: RpcClient) -> Result<unit, Error> {
    if client.closed[0] then { return Result.ok(value: ()) }
    client.closed[0] = true
    return network.stream_close(client.stream)
}

function rpc_client_is_closed(client: RpcClient) -> boolean {
    return client.closed[0]
}

function rpc_client_call(mutable client: RpcClient, method: string, args: JsonValue) -> Result<JsonValue, Error> {
    if client.closed[0] then { return Result.error(problem: rpc_err_shutdown()) }
    if client.lock.length() > 0 then {
        let locked = sync.mutex_lock(client.lock[0])
        when locked is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    let seq = client.next_seq[0]
    client.next_seq[0] = seq + 1
    let request_text = rpc_encode_request_json(method, seq, args)
    let mutable result: Result<JsonValue, Error> = Result.error(problem: rpc_err_shutdown())
    let sent = rpc_write_text(client.stream, request_text)
    when sent is {
        Result.error(problem: e) => { result = Result.error(problem: e) }
        Result.ok(value: _) => {
            let mutable reader = rpc_reader_new(client.stream)
            let next = rpc_reader_next_message(reader)
            when next is {
                Result.error(problem: e) => { result = Result.error(problem: e) }
                Result.ok(value: maybe_text) => {
                    when maybe_text is {
                        Option.none => { result = Result.error(problem: rpc_err_shutdown()) }
                        Option.some(value: text) => {
                            let decoded = rpc_decode_response_json(text)
                            when decoded is {
                                Result.error(problem: e) => { result = Result.error(problem: e) }
                                Result.ok(value: triple) => {
                                    let (resp_value, reply_value, err_text_value) = triple
                                    let resp = resp_value
                                    let reply = reply_value
                                    let err_text = err_text_value
                                    if err_text.length() > 0 then {
                                        result = Result.error(problem: rpc_error(err_text))
                                    } else if resp.seq != seq then {
                                        result = Result.error(problem: rpc_error("rpc: response sequence mismatch"))
                                    } else {
                                        result = Result.ok(value: reply)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if client.lock.length() > 0 then {
        let unlocked = sync.mutex_unlock(client.lock[0])
        when unlocked is {
            Result.error(problem: _) => { }
            Result.ok(value: _) => { }
        }
    }
    return result
}

function rpc_client_go(client: RpcClient, method: string, args: JsonValue, mutable call: RpcCall) -> RpcCall {
    let mutable call_record = RpcCall(
        service_method: method,
        args: args,
        reply: call.reply,
        error: call.error,
        done: call.done,
        reply_slot: call.reply_slot,
        error_slot: call.error_slot,
        seq: call.seq)
    call_record.service_method = method
    call_record.args = args
    let mutable done_slot = call.done
    let mutable reply_slot = call.reply_slot
    let mutable error_slot = call.error_slot
    let mutable client_copy = client
    let worker = function () -> integer {
        let outcome = rpc_client_call(client_copy, method, args)
        when outcome is {
            Result.ok(value: reply_value) => {
                reply_slot.push(reply_value)
                error_slot.push("")
            }
            Result.error(problem: e) => {
                reply_slot.push(JsonValue.json_null)
                error_slot.push(e.message)
            }
        }
        done_slot.push(true)
        return 0
    }
    let spawned = threadx.spawn(worker)
    when spawned is {
        Result.ok(value: handle) => {
            let detached = threadx.detach(handle)
            when detached is {
                Result.error(problem: _) => { }
                Result.ok(value: _) => { }
            }
        }
        Result.error(problem: _) => {
            // Spawn failed: perform synchronously so the call still completes.
            rpc_client_go_run_sync(client, method, args, done_slot, reply_slot, error_slot)
        }
    }
    return call_record
}

function rpc_client_go_run_sync(client: RpcClient, method: string, args: JsonValue, mutable done_slot: [boolean], mutable reply_slot: [JsonValue], mutable error_slot: [string]) {
    let mutable client_copy = client
    let outcome = rpc_client_call(client_copy, method, args)
    when outcome is {
        Result.ok(value: reply_value) => {
            reply_slot.push(reply_value)
            error_slot.push("")
        }
        Result.error(problem: e) => {
            reply_slot.push(JsonValue.json_null)
            error_slot.push(e.message)
        }
    }
    done_slot.push(true)
}

function rpc_call_new(method: string, args: JsonValue) -> RpcCall {
    let mutable done_slot: [boolean] = []
    let mutable reply_slot: [JsonValue] = []
    let mutable error_slot: [string] = []
    return RpcCall(
        service_method: method,
        args: args,
        reply: JsonValue.json_null,
        error: "",
        done: done_slot,
        reply_slot: reply_slot,
        error_slot: error_slot,
        seq: 0)
}

function rpc_call_is_done(call: RpcCall) -> boolean {
    return call.done.length() > 0
}

function rpc_call_result(call: RpcCall) -> Result<JsonValue, Error> {
    if call.done.length() == 0 then {
        return Result.error(problem: rpc_error("rpc: call is still in progress"))
    }
    if call.error_slot.length() > 0 and call.error_slot[call.error_slot.length() - 1].length() > 0 then {
        return Result.error(problem: rpc_error(call.error_slot[call.error_slot.length() - 1]))
    }
    if call.reply_slot.length() > 0 then {
        return Result.ok(value: call.reply_slot[call.reply_slot.length() - 1])
    }
    return Result.ok(value: JsonValue.json_null)
}

// --------------------------------------------------------- HTTP CONNECT dial

function rpc_read_http_headers(stream: TcpStream) -> Result<string, Error> {
    let mutable buffer = bytes.new()
    while true {
        when bytes.to_string(buffer) is {
            Result.ok(value: text) => {
                when strings.find(text, "\r\n\r\n") is {
                    Option.some(value: _) => { return Result.ok(value: text) }
                    Option.none => { }
                }
            }
            Result.error(problem: _) => { }
        }
        let chunk = network.stream_read(stream, 1024)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: rpc_error("rpc: unexpected EOF reading HTTP response"))
                }
                bytes.append_bytes(buffer, data)
            }
        }
    }
    return Result.error(problem: rpc_error("rpc: HTTP header read failed"))
}

function rpc_dial_http_path(network_name: string, address: string, path: string) -> Result<RpcClient, Error> {
    when net.dial(network_name, address) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: conn) => {
            let stream = conn.stream
            let connect_request = "CONNECT " + path + " HTTP/1.0\r\nUser-Agent: rpc\r\n\r\n"
            let sent = rpc_write_raw(stream, connect_request)
            when sent is {
                Result.error(problem: e) => {
                    network.stream_close(stream)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => { }
            }
            let headers = rpc_read_http_headers(stream)
            when headers is {
                Result.error(problem: e) => {
                    network.stream_close(stream)
                    return Result.error(problem: e)
                }
                Result.ok(value: text) => {
                    if not strings.contains(text, "200") then {
                        network.stream_close(stream)
                        return Result.error(problem: rpc_error("rpc: unexpected HTTP response: " + text))
                    }
                    return Result.ok(value: rpc_new_client(stream))
                }
            }
        }
    }
    return Result.error(problem: rpc_error("rpc: dial HTTP failed"))
}

function rpc_write_raw(stream: TcpStream, text: string) -> Result<unit, Error> {
    let written = network.stream_write_all(stream, bytes.from_string(text))
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

function rpc_dial_http(address: string) -> Result<RpcClient, Error> {
    return rpc_dial_http_path("tcp", address, RPC_DEFAULT_RPC_PATH)
}

function rpc_dial_http_network(network_name: string, address: string) -> Result<RpcClient, Error> {
    return rpc_dial_http_path(network_name, address, RPC_DEFAULT_RPC_PATH)
}

function rpc_server_error_error(message: string) -> string {
    return message
}

function rpc_call_done(call: RpcCall) -> [boolean] {
    return call.done
}

// Method-form aliases matching the Go Server method set.
function rpc_server_accept(server: RpcServer, listener: TcpListener) -> Result<unit, Error> {
    return rpc_accept(server, listener)
}

function rpc_server_register(server: RpcServer, name: string, handler: function(JsonValue) -> Result<JsonValue, string>) {
    rpc_server_register_name(server, name, handler)
}

function rpc_server_serve_codec(server: RpcServer, stream: TcpStream) -> Result<unit, Error> {
    return rpc_serve_codec(server, stream)
}

function rpc_server_serve_conn(server: RpcServer, stream: TcpStream) -> Result<unit, Error> {
    return rpc_serve_conn(server, stream)
}
